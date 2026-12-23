# Cloud Armor WAF & Strict SSL Policy HCL

```hcl
resource "google_compute_ssl_policy" "modern_tls" {
  name            = "${var.name_prefix}-modern-tls"
  project         = var.project_id
  profile         = "MODERN"
  min_tls_version = "TLS_1_2"
}

resource "google_compute_security_policy" "edge_waf" {
  name    = "${var.name_prefix}-edge-waf"
  project = var.project_id

  adaptive_protection_config {
    layer_7_ddos_defense_config {
      enable = true
    }
  }

  rule {
    action   = "deny(403)"
    priority = 1000
    match {
      expr {
        expression = "evaluatePreconfiguredWaf('sqli-v33-stable') || evaluatePreconfiguredWaf('xss-v33-stable')"
      }
    }
    description = "Block SQLi and XSS via Cloud Armor WAF"
  }

  rule {
    action   = "rate_based_ban"
    priority = 2000
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    rate_limit_options {
      conform_action = "allow"
      exceed_action  = "deny(429)"
      ban_duration_sec = 300
      rate_limit_threshold {
        count        = 300
        interval_sec = 60
      }
      ban_threshold {
        count        = 1000
        interval_sec = 60
      }
    }
    description = "Per-IP rate limiting and temporary ban"
  }

  rule {
    action   = "allow"
    priority = 2147483647
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
    description = "Default allow"
  }
}
```
