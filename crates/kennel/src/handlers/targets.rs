use axum::{Json, extract::State, http::StatusCode};
use serde::Serialize;
use std::sync::Arc;

use crate::AppState;

#[derive(Serialize)]
pub struct TargetGroup {
    targets: [String; 1],
    labels: Labels,
}

#[derive(Serialize)]
struct Labels {
    #[serde(rename = "__meta_kennel_kind")]
    kind: String,
}

/// Serves `GET /targets` for Prometheus's HTTP service discovery
pub async fn list(
    State(state): State<Arc<AppState>>,
) -> Result<Json<Vec<TargetGroup>>, StatusCode> {
    let deployments = state
        .store
        .deployments()
        .list_all()
        .await
        .map_err(internal)?;

    Ok(Json(
        deployments
            .into_iter()
            .filter_map(|deployment| {
                Some(TargetGroup {
                    targets: [deployment.custom_domain?],
                    labels: Labels {
                        kind: deployment.service_type,
                    },
                })
            })
            .collect(),
    ))
}

fn internal<E: std::fmt::Display>(e: E) -> StatusCode {
    tracing::error!(error = %e, "targets handler failed");
    StatusCode::INTERNAL_SERVER_ERROR
}
