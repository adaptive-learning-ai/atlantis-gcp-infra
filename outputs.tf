output "atlantis_ip" {
  description = "The IP address of the Atlantis load balancer - use this for DNS"
  value       = module.atlantis.ip_address
}

output "atlantis_url" {
  description = "The URL to access Atlantis"
  value       = "https://${var.domain}"
}

output "webhook_url" {
  description = "The webhook URL to configure in GitHub"
  value       = "https://${var.domain}/events"
}
