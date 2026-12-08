package main

import rego.v1

rc(type, after) := {"address": sprintf("%s.x", [type]), "type": type, "change": {"actions": ["create"], "after": after, "after_unknown": {}}}

pab_ok := rc("aws_s3_bucket_public_access_block", {"block_public_acls": true, "block_public_policy": true, "ignore_public_acls": true, "restrict_public_buckets": true})

test_compliant_bucket_passes if {
	count(deny) == 0 with input as {"resource_changes": [rc("aws_s3_bucket", {}), pab_ok]}
}

test_pab_flag_off_denied if {
	pab := rc("aws_s3_bucket_public_access_block", object.union(pab_ok.change.after, {"block_public_policy": false}))
	count(deny) == 1 with input as {"resource_changes": [rc("aws_s3_bucket", {}), pab]}
}

test_bucket_without_pab_denied if {
	count(deny) == 1 with input as {"resource_changes": [rc("aws_s3_bucket", {})]}
}

test_pab_in_another_module_does_not_count if {
	other := object.union(pab_ok, {"module_address": "module.other"})
	count(deny) == 1 with input as {"resource_changes": [rc("aws_s3_bucket", {}), other]}
}

test_public_policy_denied if {
	pol := json.marshal({"Statement": [{"Sid": "Public", "Effect": "Allow", "Principal": "*", "Action": "s3:GetObject", "Resource": "*"}]})
	some msg in deny with input as {"resource_changes": [rc("aws_s3_bucket_policy", {"policy": pol})]}
	contains(msg, "Public")
}

test_public_policy_aws_star_denied if {
	pol := json.marshal({"Statement": {"Effect": "Allow", "Principal": {"AWS": ["arn:aws:iam::111122223333:root", "*"]}, "Action": "s3:*", "Resource": "*"}})
	count(deny) == 1 with input as {"resource_changes": [rc("aws_s3_bucket_policy", {"policy": pol})]}
}

test_deny_star_and_service_principal_allowed if {
	pol := json.marshal({"Statement": [
		{"Effect": "Deny", "Principal": "*", "Action": "s3:*", "Resource": "*"},
		{"Effect": "Allow", "Principal": {"Service": "logging.s3.amazonaws.com"}, "Action": "s3:PutObject", "Resource": "*"},
	]})
	count(deny) == 0 with input as {"resource_changes": [rc("aws_s3_bucket_policy", {"policy": pol})]}
}

test_unknown_policy_fails_closed if {
	r := object.union(rc("aws_s3_bucket_policy", {}), {"change": {"actions": ["create"], "after": {}, "after_unknown": {"policy": true}}})
	count(deny) == 1 with input as {"resource_changes": [r]}
}

test_any_port_from_internet_denied if {
	sg := rc("aws_security_group", {"ingress": [{"from_port": 8000, "to_port": 8000, "protocol": "tcp", "cidr_blocks": ["0.0.0.0/0"], "ipv6_cidr_blocks": []}]})
	count(deny) == 1 with input as {"resource_changes": [sg]}
}

test_ipv6_world_denied if {
	r := rc("aws_vpc_security_group_ingress_rule", {"cidr_ipv6": "::/0", "from_port": 443, "to_port": 443})
	count(deny) == 1 with input as {"resource_changes": [r]}
}

test_sg_rule_ingress_denied_egress_allowed if {
	ing := rc("aws_security_group_rule", {"type": "ingress", "from_port": 443, "to_port": 443, "cidr_blocks": ["0.0.0.0/0"]})
	eg := object.union(rc("aws_security_group_rule", {"type": "egress", "from_port": 0, "to_port": 0, "cidr_blocks": ["0.0.0.0/0"]}), {"address": "eg"})
	count(deny) == 1 with input as {"resource_changes": [ing, eg]}
}

test_private_ingress_allowed if {
	sg := rc("aws_security_group", {"ingress": [{"from_port": 8000, "to_port": 8000, "protocol": "tcp", "cidr_blocks": ["10.0.0.0/16"], "ipv6_cidr_blocks": []}]})
	count(deny) == 0 with input as {"resource_changes": [sg]}
}

test_delete_is_not_judged if {
	r := object.union(rc("aws_s3_bucket", {}), {"change": {"actions": ["delete"], "after": null, "after_unknown": {}}})
	count(deny) == 0 with input as {"resource_changes": [r]}
}
