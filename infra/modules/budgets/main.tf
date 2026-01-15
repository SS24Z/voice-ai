data "google_project" "this" {
  project_id = var.project_id
}

resource "google_billing_budget_budget" "project_budget" {
  billing_account = var.billing_account
  display_name    = "budget-${var.project_id}"

  amount {
    specified_amount {
      currency_code = "USD"
      units         = floor(var.budget_amount)
    }
  }

  threshold_rules = [
    for t in var.thresholds : {
      threshold_percent = t
    }
  ]

  all_updates_rule {
    disable_default_iam_recipients = false
  }

  budget_filter {
    projects = ["projects/${data.google_project.this.number}"]
  }
}

output "budget_id" {
  value = google_billing_budget_budget.project_budget.id
}


