use crate::{ResourceProvider, ResourceRequest, run_as_root};
use kennel_config::constants::{
    UNIT_SLICE, VALKEY_ARCHIVE_DIR, VALKEY_ARCHIVE_RETENTION_DAYS, VALKEY_STATE_DIR,
};
use std::collections::{HashMap, HashSet};
use std::io::ErrorKind;
use std::time::{SystemTime, UNIX_EPOCH};
use tokio::process::Command;

/// Per-unit Valkey server running as the unit's `DynamicUser`
pub struct ValkeyProvider {
    server: String,
}

fn socket_path(user: &str) -> String {
    format!("/run/{VALKEY_STATE_DIR}/{user}/valkey.sock")
}

fn server_unit(user: &str) -> String {
    format!("valkey-{user}.service")
}

fn state_link(user: &str) -> String {
    format!("/var/lib/{VALKEY_STATE_DIR}/{user}")
}

async fn unit_active(unit: &str) -> anyhow::Result<bool> {
    let status = Command::new("systemctl")
        .args(["is-active", "--quiet", unit])
        .status()
        .await?;

    Ok(status.success())
}

async fn stop_unit(unit: &str) -> anyhow::Result<()> {
    let out = Command::new("systemctl")
        .args(["stop", "--no-ask-password", unit])
        .output()
        .await?;

    // 5 is "unit not loaded"
    if out.status.success() || out.status.code() == Some(5) {
        return Ok(());
    }

    anyhow::bail!(
        "stopping {unit} failed: {}",
        String::from_utf8_lossy(&out.stderr).trim()
    )
}

async fn archive(user: &str) -> anyhow::Result<()> {
    stop_unit(&server_unit(user)).await?;

    let secs = SystemTime::now().duration_since(UNIX_EPOCH)?.as_secs();
    let private = format!("/var/lib/private/{VALKEY_STATE_DIR}/{user}");
    let dest = format!("{VALKEY_ARCHIVE_DIR}/{secs}-{user}");
    run_as_root(
        "Kennel: archive Valkey state",
        &["mv", "--no-target-directory", "--", &private, &dest],
    )
    .await?;

    run_as_root(
        "Kennel: remove Valkey state link",
        &["rm", "-f", "--", &state_link(user)],
    )
    .await?;

    tracing::info!(user = %user, path = %dest, "archived valkey data");
    Ok(())
}

async fn prune_archive() -> anyhow::Result<()> {
    let mut entries = match tokio::fs::read_dir(VALKEY_ARCHIVE_DIR).await {
        Ok(entries) => entries,
        Err(e) if e.kind() == ErrorKind::NotFound => return Ok(()),
        Err(e) => return Err(e.into()),
    };

    let now = SystemTime::now().duration_since(UNIX_EPOCH)?.as_secs();
    let cutoff = now.saturating_sub(VALKEY_ARCHIVE_RETENTION_DAYS * 24 * 60 * 60);

    while let Some(entry) = entries.next_entry().await? {
        let name = entry.file_name();
        let Some(archived_at) = name
            .to_str()
            .and_then(|n| n.split_once('-'))
            .and_then(|(secs, _)| secs.parse::<u64>().ok())
        else {
            continue;
        };
        if archived_at >= cutoff {
            continue;
        }

        let path = entry.path();
        let path = path.to_string_lossy();
        run_as_root(
            "Kennel: remove archived Valkey state",
            &["rm", "-rf", "--one-file-system", "--", &path],
        )
        .await?;

        tracing::info!(path = %path, "removed expired valkey archive");
    }

    Ok(())
}

impl ValkeyProvider {
    pub fn new(server: String) -> Self {
        Self { server }
    }

    async fn start(&self, request: &ResourceRequest) -> anyhow::Result<()> {
        let user = &request.system_user;
        let unit = server_unit(user);

        // systemd-run refuses a unit that is still loaded and waiting to restart
        stop_unit(&unit).await?;

        let directory = format!("{VALKEY_STATE_DIR}/{user}");
        let socket = socket_path(user);
        let dir = state_link(user);
        let out = Command::new("systemd-run")
            .args(["--quiet", "--collect", "--no-ask-password"])
            .arg(format!("--unit={unit}"))
            .arg(format!(
                "--description=Kennel: Valkey for {}/{}",
                request.service_name, request.branch_slug
            ))
            .args([
                &format!("--property=Slice={UNIT_SLICE}"),
                "--property=Type=notify",
                "--property=DynamicUser=yes",
                &format!("--property=User={user}"),
                &format!("--property=StateDirectory={directory}"),
                &format!("--property=RuntimeDirectory={directory}"),
                "--property=RuntimeDirectoryMode=0700",
                "--property=Restart=always",
                "--property=RestartSec=5",
                "--property=StartLimitIntervalSec=0",
                "--",
                &self.server,
                "--port",
                "0",
                "--unixsocket",
                &socket,
                "--unixsocketperm",
                "700",
                "--dir",
                &dir,
                "--databases",
                "1",
                "--save",
                "60",
                "1",
                "--appendonly",
                "yes",
                "--appendfsync",
                "everysec",
                "--supervised",
                "systemd",
            ])
            .output()
            .await?;

        anyhow::ensure!(
            out.status.success(),
            "starting {unit} failed: {}",
            String::from_utf8_lossy(&out.stderr).trim()
        );

        tracing::info!(unit = %unit, "started valkey server");
        Ok(())
    }
}

impl ResourceProvider for ValkeyProvider {
    fn name(&self) -> &str {
        "valkey"
    }

    async fn provision(
        &self,
        request: &ResourceRequest,
        _config: &kennel_config::KennelConfig,
    ) -> anyhow::Result<HashMap<String, String>> {
        let user = &request.system_user;
        anyhow::ensure!(!user.is_empty(), "valkey is only available to services");

        if !unit_active(&server_unit(user)).await? {
            self.start(request).await?;
        }

        Ok(HashMap::from([(
            "VALKEY_URL".into(),
            format!("redis+unix://{}", socket_path(user)),
        )]))
    }

    async fn teardown(&self, request: &ResourceRequest) -> anyhow::Result<()> {
        let user = &request.system_user;
        // Static sites pass an empty user
        if user.is_empty() {
            return Ok(());
        }

        match tokio::fs::symlink_metadata(state_link(user)).await {
            Ok(_) => archive(user).await,
            Err(e) if e.kind() == ErrorKind::NotFound => stop_unit(&server_unit(user)).await,
            Err(e) => Err(e.into()),
        }
    }

    async fn reconcile(&self, active: &[ResourceRequest]) -> anyhow::Result<()> {
        let root = format!("/var/lib/{VALKEY_STATE_DIR}");
        let active_users: HashSet<&str> = active.iter().map(|r| r.system_user.as_str()).collect();

        match tokio::fs::read_dir(&root).await {
            Ok(mut entries) => {
                while let Some(entry) = entries.next_entry().await? {
                    let name = entry.file_name();
                    let Some(user) = name.to_str() else {
                        continue;
                    };
                    let plain_name = user.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_');
                    if active_users.contains(user) || !plain_name {
                        continue;
                    }

                    tracing::info!(user = %user, "archiving orphaned valkey server");
                    if let Err(e) = archive(user).await {
                        tracing::warn!(user = %user, error = %e, "failed to archive orphaned valkey server");
                    }
                }
            }
            Err(e) if e.kind() == ErrorKind::NotFound => {}
            Err(e) => return Err(e.into()),
        }

        prune_archive().await
    }
}
