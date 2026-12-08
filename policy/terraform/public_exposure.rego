# Org policy on the Terraform PLAN (JSON), not the HCL: no public S3, no ingress from the internet (#23, ADR 0012).
# The plan has the values modules compute; it also has unknowns ("known after apply"), and we fail closed on those
# when they decide exposure. Run: conftest test --policy policy/terraform plan.json
package main

import rego.v1

world := {"0.0.0.0/0", "::/0"}

changing(rc) if {
	some a in rc.change.actions
	a in {"create", "update"}
}

changes(type) := [rc |
	some rc in input.resource_changes
	rc.type == type
	changing(rc)
]

module_of(rc) := object.get(rc, "module_address", "")

# --- S3: every bucket has a public access block with all four flags on ---------------------------------------------
pab_flags := ["block_public_acls", "block_public_policy", "ignore_public_acls", "restrict_public_buckets"]

deny contains msg if {
	some rc in changes("aws_s3_bucket_public_access_block")
	some flag in pab_flags
	rc.change.after[flag] != true
	msg := sprintf("%s: %s must be true (no public S3)", [rc.address, flag])
}

# Matched per module: a module that creates a bucket must also create its access block. (Two buckets in one module
# share the check; the s3-bucket module has one bucket per instance.)
deny contains msg if {
	some rc in changes("aws_s3_bucket")
	count([p | some p in changes("aws_s3_bucket_public_access_block"); module_of(p) == module_of(rc)]) == 0
	msg := sprintf("%s: no aws_s3_bucket_public_access_block in the same module (use infra/modules/s3-bucket)", [rc.address])
}

# --- S3: no bucket policy grants anyone -------------------------------------------------------------------------
deny contains msg if {
	some rc in changes("aws_s3_bucket_policy")
	rc.change.after_unknown.policy == true
	msg := sprintf("%s: policy is unknown until apply, so it can't be checked (build ARNs from the bucket name, as infra/modules/s3-bucket does)", [rc.address])
}

deny contains msg if {
	some rc in changes("aws_s3_bucket_policy")
	is_string(rc.change.after.policy)
	some st in as_array(json.unmarshal(rc.change.after.policy).Statement)
	st.Effect == "Allow"
	anyone(st.Principal)
	msg := sprintf("%s: statement %v allows Principal \"*\" (public bucket)", [rc.address, object.get(st, "Sid", "(no Sid)")])
}

as_array(x) := x if is_array(x)

as_array(x) := [x] if not is_array(x)

anyone(p) if p == "*"

anyone(p) if {
	is_object(p)
	some v in as_array(object.get(p, "AWS", []))
	v == "*"
}

# --- Network: no ingress from the internet, on any port ------------------------------------------------------------
# Scanners only flag SSH/RDP; our rule is "nothing reachable from the internet" (a load balancer gets a reviewed
# exception when one exists).
deny contains msg if {
	some rc in changes("aws_security_group")
	some rule in rc.change.after.ingress
	some cidr in array.concat(object.get(rule, "cidr_blocks", []), object.get(rule, "ipv6_cidr_blocks", []))
	cidr in world
	msg := sprintf("%s: ingress %v-%v/%v from %v (nothing is reachable from the internet)", [rc.address, rule.from_port, rule.to_port, rule.protocol, cidr])
}

deny contains msg if {
	some rc in changes("aws_security_group_rule")
	rc.change.after.type == "ingress"
	some cidr in array.concat(object.get(rc.change.after, "cidr_blocks", []), object.get(rc.change.after, "ipv6_cidr_blocks", []))
	cidr in world
	msg := sprintf("%s: ingress %v-%v from %v (nothing is reachable from the internet)", [rc.address, rc.change.after.from_port, rc.change.after.to_port, cidr])
}

deny contains msg if {
	some rc in changes("aws_vpc_security_group_ingress_rule")
	some k in ["cidr_ipv4", "cidr_ipv6"]
	rc.change.after[k] in world
	msg := sprintf("%s: ingress from %v (nothing is reachable from the internet)", [rc.address, rc.change.after[k]])
}

# Fail closed: an ingress source we can't see at plan time can't be approved.
deny contains msg if {
	some rc in changes("aws_security_group")
	rc.change.after_unknown.ingress == true
	msg := sprintf("%s: ingress rules unknown until apply, can't be checked", [rc.address])
}
