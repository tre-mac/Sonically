#!/usr/bin/env bash
# tfclean.sh: cleans Terraform's generated.tf, then tests it.
# Usage (from infra/staging):  ../tfclean.sh            (cleans generated.tf)
#                              ../tfclean.sh other.tf   (cleans another file)
set -euo pipefail                      # Stop at the first failing command or unset variable

FILE="${1:-generated.tf}"              # File to clean: first argument, or generated.tf by default
[ -f "$FILE" ] || { echo "No $FILE here. Run terraform plan -generate-config-out=$FILE first."; exit 1; }

cp "$FILE" "$FILE.bak"                 # Backup copy, in case a line you needed gets removed
echo "== Backup saved as $FILE.bak"

# --- Step 1: remove junk lines -------------------------------------------------
perl -i -ne '
  BEGIN {
    # Output-only (computed) attributes: AWS sets these; they cannot be in your code.
    # Matched ONLY at the top level of a resource (exactly 2 spaces of indent), so
    # nested settings with the same name, like an origin domain_name, are kept.
    %computed = map { $_ => 1 } qw(
      id arn etag status region tags_all caller_reference domain_name hosted_zone_id
      last_modified_time in_progress_validation_batches logging_v1_enabled
      trusted_key_groups trusted_signers api_endpoint execution_arn invoke_url
      create_date unique_id attachment_count policy_id bucket_domain_name
      bucket_region bucket_regional_domain_name stream_arn stream_label
      invoke_arn qualified_arn qualified_invoke_arn response_streaming_invoke_arn
      signing_job_arn signing_profile_version_arn source_code_size version
      last_modified integration_response_selection_expression
    );
  }
  if ($skip) {                                  # Inside a multi-line computed value being removed
    $depth += tr/[{(// - tr/]})//;              # Track open vs. closed brackets
    $skip = 0 if $depth <= 0;                   # Stop skipping once the brackets balance
    next;                                       # Drop this line
  }
  if (/^  (\w+)\s*=/ && $computed{$1}) {        # Top-level line whose name is in the list
    $depth = tr/[{(// - tr/]})//;               # Does its value continue onto later lines?
    $skip = 1 if $depth > 0;                    # If so, drop the following lines too
    next;                                       # Drop this line
  }
  next if /=\s*(null|"")\s*$/;                  # Unused settings:  x = null  or  x = ""
  next if /^\s*\w+_prefix\s*=/;                 # name_prefix, bucket_prefix, ... (conflict with the full name)
  next if /^\s*tags\s*=\s*\{\}\s*$/;            # Empty tags
  print;                                        # Keep every other line
' "$FILE"
echo "== Removed computed, empty and conflicting lines"

terraform fmt "$FILE" >/dev/null       # Re-align the = signs and indentation neatly

# --- Step 2: warn about your account number ------------------------------------
if grep -nE '[0-9]{12}' "$FILE"; then  # Any 12-digit number (account IDs are 12 digits)
  echo "!! Replace the account number(s) above with \${var.account_id} before committing."
fi

# --- Step 3: syntax and settings check -----------------------------------------
echo "== terraform validate"
if ! terraform validate -no-color; then
  echo "!! Fix the errors above (file + line are shown), then run this script again."
  exit 1
fi

# --- Step 4: the real test: does the code match AWS exactly? ---------------------
echo "== terraform plan"
terraform plan -no-color | tee /tmp/tfclean-plan.txt | grep -E '^ +[~+-] |^Plan:|^No changes' || true
if grep -qE 'No changes|Plan: [0-9]+ to import, 0 to add, 0 to change, 0 to destroy' /tmp/tfclean-plan.txt; then
  echo "PASS: code matches AWS. Next:  cat $FILE >> main.tf && rm $FILE $FILE.bak"
else
  echo "FAIL: the plan wants to add, change or destroy something. Check the ~ / + / - lines above."
  exit 1
fi
