---
name: terraform-mtls-and-edge-waf
description: >-
  Configure Cloud Armor WAF policies, strict TLS 1.2+ SSL policies, and
  zero-trust internal mTLS between edge proxies and private application VMs
  in Terraform. Use when hardening public ingress, preventing OWASP/DDoS attacks,
  or securing edge-to-backend traffic.
---

# Terraform Edge WAF, TLS & Internal mTLS

Use this skill to protect public-facing endpoints against Layer-7 attacks and encrypt/authenticate all east-west traffic between edge proxies and private backend VMs.

## 1. Cloud Armor WAF & Rate Limiting (Load-Balanced Ingress)

When fronting services with a GCP External HTTPS Load Balancer, attach a `google_compute_security_policy`:
- **OWASP Top-10 Rules:** Enable preconfigured WAF expressions (`evaluatePreconfiguredWaf('sqli-v33-stable')`, `xss-v33-stable`, `lfi-v33-stable`, `rfi-v33-stable`, `scannerdetection-v33-stable`).
- **Rate-Based Ban / Throttling:** Add a `rate_based_ban` or `throttle` rule on sensitive endpoints (e.g., `/login`, `/api/auth/*`, `/otp`) to mitigate brute-force and credential stuffing.
- **Adaptive Protection:** Enable `adaptive_protection_config { layer_7_ddos_defense_config { enable = true } }` for automated L7 DDoS detection.

## 2. Strict TLS Policy (`TLS_1_2` Minimum)

Never leave SSL policies at default `TLS_1_0` / `COMPATIBLE`:
- Provision `google_compute_ssl_policy` with `min_tls_version = "TLS_1_2"` and `profile = "MODERN"` (or `"RESTRICTED"` for strict compliance).
- On edge proxy VMs (Nginx/Caddy/Envoy), enforce `TLSv1.2 TLSv1.3`, ECDSA certificates, `ssl_prefer_server_ciphers`, and HSTS (`Strict-Transport-Security`).

## 3. Zero-Trust Internal mTLS (Edge → Private App)

Never forward unencrypted HTTP between an edge VM and private app VMs:
- **Mutual TLS:** Terminate public TLS at the edge proxy, then re-encrypt over internal VPC using a private CA and short-lived leaf certificates (e.g., 90-day rotation) with `ssl_verify_client on`.
- **Loopback Binding:** On private app VMs, bind application containers to `127.0.0.1:<app_port>` and expose only the local mTLS reverse proxy on `<private_ip>:8443`, firewalled exclusively to the edge VM's Service Account/tag.
- **Fail-Closed Routing:** Default any webhook, admin, or internal route allowlist to `[]` (`403 Forbidden`) until explicitly approved paths are configured.

## Reference
- See [cloud-armor-and-ssl-policy.md](./references/cloud-armor-and-ssl-policy.md) for production Cloud Armor WAF + SSL Policy HCL.
