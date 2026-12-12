# Redacts secret-bearing values from Terraform's human-readable output.
#
# This repo is public, so logs, job summaries and PR comments are too. Terraform
# prints resource IDs in progress lines ("Refreshing state... [id=...]"), and the
# ID of a random_id resource is the generated secret itself. Its attributes are
# not marked sensitive either, so plans that replace or destroy one print them.
#
# Usage: terraform plan -no-color 2>&1 | awk -f redact-terraform.awk

# Progress lines: greedy to the last "]" because IDs can contain brackets.
/\[id=/ { sub(/\[id=.*\]/, "[id=REDACTED]") }

# Attributes of random_* resource blocks, up to the block's closing brace.
/^[^"]*resource "random_/ { in_random = 1; print; fflush(); next }
in_random && /^[ ]*}[ ]*$/ { in_random = 0 }
in_random {
  gsub(/"[^"]*"/, "\"REDACTED\"")
}

{ print; fflush() }
