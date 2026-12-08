<p align="center">
  <a href="https://aircloud.com.pl"><img src=".github/assets/banner.png" alt="AIRCLOUD: DevOps, cloud and AI engineering" width="100%"></a>
</p>

# aws-infrastructure-examples

**AWS Infrastructure Examples — a composed, validated Terraform stack built from AIRCLOUD-PL modules.**

[![CI](https://github.com/AIRCLOUD-PL/aws-infrastructure-examples/actions/workflows/ci.yml/badge.svg)](https://github.com/AIRCLOUD-PL/aws-infrastructure-examples/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Release](https://img.shields.io/github/v/release/AIRCLOUD-PL/aws-infrastructure-examples?sort=semver)](https://github.com/AIRCLOUD-PL/aws-infrastructure-examples/releases)

Real AIRCLOUD-PL AWS modules wired together, end to end. This repository is **not a
module** and has no root configuration — it is where several modules meet and
depend on each other, so you can see a stack working as one thing instead of in
isolation. For single-module examples see the `examples/` directory of each module
repository (listed in the [module catalog](https://aircloud-pl.github.io/)).

## What's inside

```
aws-infrastructure-examples/
├── examples/
│   └── basic-stack/main.tf   # working example: VPC + private RDS + Secrets
│                              # Manager + IAM, genuinely wired together
└── test/examples_test.go     # Go test skeleton: checks that the example and docs exist
```

### `examples/basic-stack/`

A private-database stack built from four AIRCLOUD-PL modules:

1. [`aws-vpc-module`](https://github.com/AIRCLOUD-PL/aws-vpc-module) creates a VPC with public and private subnets across two Availability Zones, plus a NAT Gateway.
2. [`aws-rds-module`](https://github.com/AIRCLOUD-PL/aws-rds-module) creates an RDS instance placed in the VPC's private subnets, reachable only from inside the VPC.
3. [`aws-secrets-manager-module`](https://github.com/AIRCLOUD-PL/aws-secrets-manager-module) creates a secret holding the master password RDS generated for the instance.
4. [`aws-iam-module`](https://github.com/AIRCLOUD-PL/aws-iam-module) creates an IAM role whose policy grants read access to exactly that secret.

Why this composition: a private database is the one resource in this catalog that
genuinely needs a network *and* a generated credential *and* an access grant to be
usable end to end, so the example exercises every kind of dependency a real stack
has, not just a chain of resource IDs:

- **Resource dependency** — `rds.subnet_ids` / `vpc_security_group_ids` come from the
  `vpc` module's `private_subnet_ids` output and from a security group scoped to that
  same VPC's CIDR: the database literally lives inside the network the first module
  created, reachable only from it.
- **Generated-value dependency** — the secret's value is `rds`'s own
  `generated_password` output. The password that lands in Secrets Manager is the one
  that actually works against the database that actually exists; nothing is typed
  as a literal.
- **Access dependency** — the IAM role's inline policy names the secret's own ARN
  (from `aws-secrets-manager-module`'s output) as its `Resource`, so the role can
  read exactly that one secret and nothing else.

The `aws_security_group` resource is a plain provider resource, not a catalog
module: this catalog has no "security group" module of its own (not a resource
family worth its own repo), but `aws-rds-module` explicitly does not create
security groups and expects the caller to supply IDs — so the example wires one in
directly, scoped to the `vpc` module's CIDR.

Try it locally (no AWS credentials needed to validate):

```bash
cd examples/basic-stack
terraform init -backend=false
terraform validate
```

## Usage

Consume the modules from your own root configuration with a pinned tag.
`examples/basic-stack/` shows the full, wired-together pattern; in short:

```hcl
module "vpc" {
  source = "git::https://github.com/AIRCLOUD-PL/aws-vpc-module.git?ref=v1.0.0"
  # ...
}

module "rds" {
  source = "git::https://github.com/AIRCLOUD-PL/aws-rds-module.git?ref=v1.0.0"
  subnet_ids             = values(module.vpc.private_subnet_ids)
  vpc_security_group_ids = [aws_security_group.rds.id]
  # ...
}

module "secrets" {
  source = "git::https://github.com/AIRCLOUD-PL/aws-secrets-manager-module.git?ref=v1.0.0"
  # secret_value = module.rds.generated_password
  # ...
}

module "iam" {
  source = "git::https://github.com/AIRCLOUD-PL/aws-iam-module.git?ref=v1.0.0"
  # ...
}
```

Check the repository locally the same way CI does:

```bash
git clone https://github.com/AIRCLOUD-PL/aws-infrastructure-examples.git
cd aws-infrastructure-examples
terraform fmt -check -recursive
```

## Contributing

See the [catalog-wide contribution guide](https://github.com/AIRCLOUD-PL/.github/blob/main/.github/CONTRIBUTING.md) — this repo inherits it automatically and doesn't need its own copy.

## License

MIT, see [LICENSE](LICENSE).

## Reference

<!-- BEGIN_TF_DOCS -->
This repository has no root module, so there are no generated inputs or outputs here.
See `examples/basic-stack/main.tf` and the module repositories for their generated reference.
<!-- END_TF_DOCS -->

---

## Part of the AIRCLOUD AWS module catalog

Browse all modules with usage snippets in the [module catalog](https://aircloud-pl.github.io/) or on [github.com/AIRCLOUD-PL](https://github.com/AIRCLOUD-PL). Built and maintained by [AIRCLOUD](https://aircloud.com.pl): DevOps, cloud and AI engineering. Need a hand with AWS landing zones or platform engineering? See [aircloud.com.pl/consulting](https://aircloud.com.pl/consulting).
