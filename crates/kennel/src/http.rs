use axum::{
    Router,
    routing::{get, post},
};
use std::sync::Arc;

use crate::AppState;
use crate::handlers::{deployments, metrics, nixbot, targets, webhook};

pub fn router(state: Arc<AppState>) -> Router {
    Router::new()
        .route("/webhook", post(webhook::handle))
        .route("/nixbot", post(nixbot::handle))
        .route("/metrics", get(metrics::scrape))
        .route("/targets", get(targets::list))
        .route("/deployments/{id}/health", get(deployments::health))
        .route(
            "/projects/{project}/branches/{branch}",
            get(deployments::branch),
        )
        .with_state(state)
}
