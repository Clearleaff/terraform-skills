---
name: terraform-network-security
description: >-
  Provision hardened VPC topologies, private subnets, static Cloud NAT outbound IPs,
  least-privilege GCP firewall rules, and edge-proxy ingress in Terraform. Use when
  designing or modifying VPCs, subnets, Cloud NAT, firewall rules, or edge/private VM
  networking.
---

# Terraform Network Security & Topology

Use this skill to build zero-trust, two-tier VPC networks with predictable ingress/egress IPs and fail-closed firewalling.

## 1. Two-Subnet VPC Architecture

Isolate public reverse proxies from application/data workloads:
- **Public Edge Subnet (`<prefix>-edge-subnet`, e.g., `10.x.1.0/24`):** Hosts only hardened reverse-proxy/edge VMs with a reserved regional static external IP (`google_compute_address`).
- **Private App Subnet (`<prefix>-app-subnet`, e.g., `10.x.2.0/24`):** Hosts application, database, and worker VMs with **no public IPs** (`access_config` omitted) and `private_ip_google_access = true`.
- Set `auto_create_subnetworks = false` and `routing_mode = "REGIONAL"` on `google_compute_network`.

## 2. Static Outbound IP via Cloud NAT (`MANUAL_ONLY`)

Never rely on `AUTO_ONLY` for production workloads that call IP-allowlisted external services (SMTP relays, payment/partner APIs, webhooks):
- Reserve a regional static external IP (`google_compute_address` with `address_type = "EXTERNAL"`).
- Configure `google_compute_router_nat` with:
  - `nat_ip_allocate_option = "MANUAL_ONLY"`
  - `nat_ips = [google_compute_address.nat_ip.self_link]`
  - `source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"` targeting the private app subnet(s).
  - Enable `log_config { enable = true; filter = "ERRORS_ONLY" }`.
- **Operational Warning:** Switching an existing NAT from `AUTO_ONLY` to `MANUAL_ONLY` releases the old ephemeral IP and assigns the new reserved static IP—update external IP allowlists immediately after apply.

## 3. Hardened Firewall Rules

Apply explicit priorities and service-account or network-tag scoping:
1. **Default-Deny Egress (`priority = 65534`):** Deny `0.0.0.0/0` egress on private app tags, then explicitly allow only required destinations (`443`, `587`, `53`, internal VPC CIDRs).
2. **256-CIDR Rule Limit:** GCP firewall policy rules (`google_compute_network_firewall_policy_rule`) allow at most **256** CIDR ranges per rule (always check limits for your specific firewall resource type). If allowlisting large CDN/cloud IP sets, chunk CIDRs into `chunklist(sort(distinct(var.allowed_cidrs)), 250)` across indexed rules.
3. **IAP-Only Admin SSH (`priority = 1000`):** Allow `tcp/22` **only** from `35.235.240.0/20` (Cloud IAP). Never allow `0.0.0.0/0` on SSH/admin ports.
4. **Edge-to-App Internal Traffic:** Allow `tcp/8443` (or `tcp/443` mTLS) **only** from the edge SA/tag to the app SA/tag—never expose app ports directly to the internet.

## 4. GCE Docker Host `DOCKER-USER` & Metadata Guardrail

When provisioning Docker hosts via Terraform startup scripts or config management:
- GCE containers use `169.254.169.254` for **both** Instance Metadata (`tcp/80`) and **DNS resolution (`udp/53`, `tcp/53`)**.
- If blocking `169.254.169.254` in `DOCKER-USER` to prevent SSRF metadata theft, **always allow `udp/53` and `tcp/53` first**; otherwise container DNS breaks and outbound connections time out.
- Allow `169.254.169.254:80` only for specific container bridge IPs that legitimately require ADC tokens.

## 5. Edge Proxy Fail-Closed Defaults

- Default sensitive/webhook/admin route allowlists (e.g., `approved_webhook_paths = []`) to fail-closed (`403 Forbidden`).
- Configure rate limiting and `trusted_proxies` explicitly in templated Nginx/proxy configs.

## Reference
- See [firewall-and-nat-patterns.md](./references/firewall-and-nat-patterns.md) for reusable HCL modules (VPC, `MANUAL_ONLY` Cloud NAT, chunked egress rules, IAP SSH).
