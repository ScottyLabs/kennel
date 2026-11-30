pub mod garage;
pub mod postgres;
pub mod sqlite;
pub mod valkey;

use kennel_config::{Environment, KennelConfig};
use std::collections::HashMap;

#[derive(Debug, Clone)]
pub struct ResourceRequest {
    pub project_name: String,
    pub service_name: String,
    pub branch_slug: String,
    pub environment: Environment,
    pub system_user: String,
}

#[expect(async_fn_in_trait, reason = "provider futures don't need to be Send")]
pub trait ResourceProvider {
    fn name(&self) -> &str;
    async fn provision(
        &self,
        request: &ResourceRequest,
        config: &KennelConfig,
    ) -> anyhow::Result<HashMap<String, String>>;
    async fn teardown(&self, request: &ResourceRequest) -> anyhow::Result<()>;
    async fn reconcile(&self, active: &[ResourceRequest]) -> anyhow::Result<()>;
}

async fn run_as_root(description: &str, command: &[&str]) -> anyhow::Result<()> {
    let out = tokio::process::Command::new("systemd-run")
        .args([
            "--quiet",
            "--wait",
            "--collect",
            "--no-ask-password",
            "--service-type=oneshot",
        ])
        .arg(format!("--description={description}"))
        .arg("--")
        .args(command)
        .output()
        .await?;

    anyhow::ensure!(
        out.status.success(),
        "{} failed: {}",
        command.join(" "),
        String::from_utf8_lossy(&out.stderr).trim()
    );
    Ok(())
}

pub enum Provider {
    Postgres(postgres::PostgresProvider),
    Sqlite(sqlite::SqliteProvider),
    Valkey(valkey::ValkeyProvider),
    Garage(garage::GarageProvider),
}

impl ResourceProvider for Provider {
    fn name(&self) -> &str {
        match self {
            Self::Postgres(p) => p.name(),
            Self::Sqlite(s) => s.name(),
            Self::Valkey(v) => v.name(),
            Self::Garage(g) => g.name(),
        }
    }

    async fn provision(
        &self,
        request: &ResourceRequest,
        config: &KennelConfig,
    ) -> anyhow::Result<HashMap<String, String>> {
        match self {
            Self::Postgres(p) => p.provision(request, config).await,
            Self::Sqlite(s) => s.provision(request, config).await,
            Self::Valkey(v) => v.provision(request, config).await,
            Self::Garage(g) => g.provision(request, config).await,
        }
    }

    async fn teardown(&self, request: &ResourceRequest) -> anyhow::Result<()> {
        match self {
            Self::Postgres(p) => p.teardown(request).await,
            Self::Sqlite(s) => s.teardown(request).await,
            Self::Valkey(v) => v.teardown(request).await,
            Self::Garage(g) => g.teardown(request).await,
        }
    }

    async fn reconcile(&self, active: &[ResourceRequest]) -> anyhow::Result<()> {
        match self {
            Self::Postgres(p) => p.reconcile(active).await,
            Self::Sqlite(s) => s.reconcile(active).await,
            Self::Valkey(v) => v.reconcile(active).await,
            Self::Garage(g) => g.reconcile(active).await,
        }
    }
}
