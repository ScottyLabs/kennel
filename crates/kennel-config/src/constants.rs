use std::time::Duration;

pub const API_HOST: &str = "127.0.0.1";
pub const DEFAULT_API_PORT: u16 = 3000;
pub const DEFAULT_EPHEMERAL_DOMAIN: &str = "scottylabs.net";
pub const CADDY_ADMIN_URL: &str = "http://localhost:2019";
pub const CADDY_SERVER_NAME: &str = "srv0";

pub const DEFAULT_DB_PATH: &str = "/var/lib/kennel/kennel.db";

pub const SITES_BASE_DIR: &str = "/var/lib/kennel/sites";
pub const GC_ROOTS_DIR: &str = "/nix/var/nix/gcroots/kennel";
pub const LOGS_DIR: &str = "/var/lib/kennel/logs";
pub const VALKEY_STATE_DIR: &str = "kennel-valkey";
pub const VALKEY_ARCHIVE_DIR: &str = "/var/lib/kennel/valkey-archive";
pub const VALKEY_ARCHIVE_RETENTION_DAYS: u64 = 30;
pub const SQLITE_STATE_DIR: &str = "kennel-sqlite";
pub const SQLITE_DB_FILE: &str = "data.db";

pub const KENNEL_CONFIG_SCHEMA_VERSION: u32 = 1;

pub const ARTIFACT_FETCH_GRACE: Duration = Duration::from_secs(15 * 60);
pub const TEARDOWN_GRACE_PERIOD: Duration = Duration::from_secs(30);
pub const RECONCILE_INTERVAL: Duration = Duration::from_secs(30);
pub const SECRET_REFRESH_INTERVAL: Duration = Duration::from_secs(5 * 60);
pub const SHUTDOWN_TIMEOUT: Duration = Duration::from_secs(300);
pub const UNIT_STOP_TIMEOUT: Duration = Duration::from_secs(10);

pub const HEALTHCHECK_PATH: &str = "/api/health";
pub const HEALTHCHECK_TIMEOUT: Duration = Duration::from_secs(2);
pub const HEALTHCHECK_INTERVAL: Duration = Duration::from_secs(2);
pub const HEALTHCHECK_STARTUP_GRACE: Duration = Duration::from_secs(60);

pub const UNIT_SLICE: &str = "kennel.slice";
pub const UNIT_START_LIMIT_BURST: u32 = 5;
pub const UNIT_START_LIMIT_INTERVAL: Duration = Duration::from_secs(300);

pub const PORT_RANGE_START: u16 = 10000;
pub const PORT_RANGE_SIZE: u16 = 50000;

pub const DEPLOYMENT_EXPIRY_DAYS: i64 = 7;
pub const LOG_RETENTION_DAYS: i64 = 30;
