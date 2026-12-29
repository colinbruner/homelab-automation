output "nodes" {
  description = "Node addresses, for apply-config.sh in homelab-talos."
  value       = { for name, n in var.nodes : name => n.ip }
}
