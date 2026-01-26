output "workspaceId" {
  description = "The id of the workspace"
  value       = module.log_analytics_workspace.resource_id
}

output "appInsightsId" {
  description = "The id of the App Insights resource"
  value       = module.shared_apim_insight.resource_id
}

output "instrumentationKey" {
  description = "The instrumentation key of the application insights"
  value       = module.shared_apim_insight.instrumentation_key
}
