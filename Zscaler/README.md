# Zscaler Policy-as-Code

A Terraform + GitHub Actions workflow for managing **Zscaler ZIA and ZPA**
policies in the lab tenant (`demo-zscaler` HCP Terraform org, project
`zscaler-iac`, workspace `zscaler-dev`). All changes go through a pull request,
are reviewed by one peer, and are applied automatically on merge to `main`.

---

## 1. Objective

Today every URL filter, location, app segment or access rule in the Zscaler
lab is created by clicking through the admin console. That works for a handful
of changes but breaks down as the catalogue grows: no version history, no
peer review, no rollback, and every operator has to know the UI by heart.

This project replaces console clicks with **a Git pull request**. Concretely,
once this repo is in place an engineer can:

| Want to… | Today (console) | With this repo |
|---|---|---|
| Block a URL category | Log in → Policies → URL Filtering → fill 8 fields | Add one YAML file, open PR |
| Onboard a new site | Manually create location + static IPs + VPN cred | Add one YAML file, open PR |
| Publish an internal app | Create segment group, server group, app segment, access rule (4 screens) | Add 3–4 YAML files in one PR |
| Roll back a change | Hope someone remembers what it looked like | `git revert`, merge |
| Audit a change | Search admin logs | Look at the PR |

What is **in scope** of the code that exists in this repo today:

| Domain | Resource type | Module | Policy folder |
|---|---|---|---|
| ZIA  | URL filtering rules        | `modules/zia/url-filtering-rule`    | `policies/zia/url-filtering/` |
| ZIA  | SSL inspection rules       | `modules/zia/ssl-inspection-rule`   | `policies/zia/ssl-inspection/` |
| ZIA  | Locations + static IPs + VPN cred | `modules/zia/location-management` | `policies/zia/locations/` |
| ZPA  | Segment groups             | `modules/zpa/segment-group`         | `policies/zpa/segment-groups/` |
| ZPA  | Server groups + servers    | `modules/zpa/server-group`          | `policies/zpa/server-groups/` |
| ZPA  | Application segments       | `modules/zpa/application-segment`   | `policies/zpa/app-segments/` |
| ZPA  | Access policy rules        | `modules/zpa/access-policy`         | `policies/zpa/access-rules/` |

What is **out of scope** for now (deliberate, can be added in M2/M3):
ZIA firewall rules, ZIA DLP, ZIA tenant restriction, ZPA timeout / forwarding
policies, ZPA inspection, posture profiles, IdP / SCIM configuration.

---

## 2. Intro to the Zscaler lab environment

If you have never opened the Zscaler console before, this section gives you
just enough to understand what the rest of the document is automating.

### 2.1 The two products we care about

Zscaler sells many services; for this repo only two matter.

* **ZIA — Zscaler Internet Access.**
  Outbound traffic from a user / branch to the public Internet (SaaS, web).
  Think of it as a cloud-delivered secure web gateway. Policies decide *what
  a user is allowed to reach on the Internet* and *whether the traffic is
  inspected*.

* **ZPA — Zscaler Private Access.**
  Inbound-style access from a user to **internal** apps that live in your
  datacentre or cloud VPC. Replaces a VPN. Policies decide *which user can
  reach which internal app*, without ever putting the user on the network.

The two share the same login console but are configured independently and
have separate Terraform providers.

### 2.2 The objects you build with, by product

ZIA building blocks (the lab uses these):

| Object              | What it is                                                  |
|---------------------|-------------------------------------------------------------|
| Location            | A site / branch identified by public IP(s) or VPN credential |
| URL Filtering rule  | Allow / Block / Caution traffic to URL categories            |
| SSL Inspection rule | Decide whether TLS is decrypted for a given category / app   |

ZPA building blocks (the lab uses these):

```
                  +-------------------+
                  |  App Connector    |   sits next to your apps,
                  |  Group            |   talks outbound to Zscaler
                  +---------+---------+
                            |
              +-------------+--------------+
              |                            |
      +-------v-------+            +-------v---------+
      | Server Group  |  contains  | Application      |
      |  + Servers    +----------->| Segment          |  the actual app
      +---------------+            | (domains+ports)  |  users connect to
                                   +--------+---------+
                                            |
                                     belongs to
                                            v
                                   +------------------+
                                   |  Segment Group   |  logical bucket
                                   +------------------+
                                            |
                                   referenced by
                                            v
                                   +-------------------+
                                   | Access Policy     |  who can reach it
                                   | Rule              |  (SCIM group, etc.)
                                   +-------------------+
```

So publishing one internal app is **never just one click** — it is at least
four linked objects. Doing this in Terraform is where the biggest time saving
comes from.

### 2.3 How a change is made traditionally (console)

1. Operator logs into `console.zscaler.com`.
2. Navigates to the right product area (ZIA Policies → URL Filtering, or
   ZPA → Segmentation → Segment Groups, etc.).
3. Clicks **Add**, fills the form, hits **Save**.
4. Clicks the **Activate** button at the top right (Zscaler stages changes,
   nothing is live until Activate).
5. There is no peer review and no version history beyond the admin audit log.

### 2.4 How a change is made in this lab (with this repo)

1. Engineer adds or edits a YAML file under `policies/…`.
2. Opens a pull request against `main`.
3. GitHub Actions runs `terraform plan` in HCP Terraform Cloud and posts the
   plan summary on the PR (resources to add / change / destroy + link to
   the run).
4. One peer reviews and approves.
5. Merge to `main` triggers `terraform apply`, which calls the Zscaler
   OneAPI on our behalf and activates the change.

Everything below explains how step 3–5 work.

---

## 3. Automating with Terraform

### 3.0 Prerequisites (one-time setup)

Before the workflow can run end-to-end, three things must exist outside the
repo. Do these once per environment.

**1. GitHub repository secret** (Settings → Secrets and variables → Actions):

| Secret | Value |
|---|---|
| `TF_API_TOKEN` | HCP Terraform user or team API token with write access to the `zscaler-dev` workspace |

**2. HCP Terraform workspace `zscaler-dev` settings** (Settings → General):

| Setting | Value |
|---|---|
| Working Directory | `live` |
| Execution Mode    | Remote |
| Terraform Version | `>= 1.6.0` |

> The **Working Directory** must match `CONFIG_DIRECTORY` in the GitHub
> workflows. If they disagree, HCP will look for `.tf` files in a path
> that does not exist in the uploaded bundle and fail with
> *"No Terraform configuration files found in working directory"*.

**3. HCP workspace environment variables** (Variables tab → category **env**):

| Name | Value (lab) | Sensitive |
|---|---|---|
| `ZSCALER_CLIENT_ID`     | *OneAPI client id*     | yes |
| `ZSCALER_CLIENT_SECRET` | *OneAPI client secret* | yes |
| `ZSCALER_VANITY_DOMAIN` | `eytest`               | no  |
| `ZIA_CLOUD`             | `zscalertwo`           | no  |
| `ZPA_CUSTOMER_ID`       | *ZPA tenant/customer id* | yes |
| `ZPA_CLOUD`             | `PRODUCTION` *(legacy auth only)* | no  |

> Enabled ZPA policies also require `ZPA_CUSTOMER_ID` in the HCP workspace.
> The bundled demo ZPA policy YAMLs ship with `enabled: false` so the default
> speculative plan can run before ZPA credentials are configured.

### 3.1 Repository layout

```
Terraform Scripts/Zscaler/
├── live/                 root module — what HCP Terraform actually runs
│   ├── backend.tf        cloud { demo-zscaler / zscaler-iac / zscaler-dev }
│   ├── providers.tf      zscaler/zia + zscaler/zpa providers (OneAPI)
│   ├── variables.tf      "policies_root" + "environment"
│   ├── locals.tf         loads every YAML file under ../policies into maps
│   ├── zia_url_filtering.tf
│   ├── zia_ssl_inspection.tf
│   ├── zia_locations.tf
│   ├── zpa_groups.tf      segment-groups + server-groups
│   ├── zpa_app_segments.tf
│   └── zpa_access_policies.tf
│
├── modules/              reusable building blocks, no state of their own
│   ├── zia/{url-filtering-rule, ssl-inspection-rule, location-management}
│   └── zpa/{segment-group, server-group, application-segment, access-policy}
│
└── policies/             YAML — the only thing routine work touches
    ├── zia/{url-filtering, ssl-inspection, locations}/*.yaml
    └── zpa/{segment-groups, server-groups, app-segments, access-rules}/*.yaml
```

Three layers, each with a single responsibility:

* `modules/` know how to call one Zscaler resource correctly. They never
  know which rule is being created.
* `live/` is the only place that talks to HCP / the providers. It loads
  every YAML file in `policies/` and feeds them into the modules via
  `for_each`. The Terraform address of every rule is deterministic
  (`module.zia_url_filtering["block-social-media"]`).
* `policies/` is plain data. One YAML file = one rule. This is the layer
  engineers edit. They never see HCL.

### 3.2 Authentication flow

There are two trust boundaries to cross: GitHub → HCP, and HCP → Zscaler.

```
+-----------+   TF_API_TOKEN    +----------------+   ZSCALER_CLIENT_ID/SECRET   +-----------+
|  GitHub   | ----------------> |  HCP Terraform | ---------------------------> |  Zscaler  |
|  Actions  |  (repo secret)    |  Cloud         |  (workspace env vars,        |  OneAPI   |
+-----------+                   |  demo-zscaler /  |   sensitive secret)          +-----------+
                                |  zscaler-dev   |
                                +----------------+
```

| Secret / variable        | Stored where                       | Used by                             |
|--------------------------|------------------------------------|-------------------------------------|
| `TF_API_TOKEN`           | GitHub repo **secret**             | Workflow → HCP API (upload + run)   |
| `ZSCALER_CLIENT_ID`      | HCP workspace **env var**          | `zia` + `zpa` provider, OneAPI auth |
| `ZSCALER_CLIENT_SECRET`  | HCP workspace **env var** (sensitive) | `zia` + `zpa` provider           |
| `ZSCALER_VANITY_DOMAIN`  | HCP workspace env var              | `zia` + `zpa` provider              |
| `ZIA_CLOUD`              | HCP workspace env var              | `zia` provider only (e.g. `zscalertwo`) |
| `ZPA_CLOUD`              | HCP workspace env var              | `zpa` provider only (e.g. `PRODUCTION`) |

Both providers run with `use_legacy_client = false`, which tells them to use
OneAPI and read the `ZSCALER_*` / `ZIA_CLOUD` / `ZPA_CLOUD` variables from the
environment. As a
result:

* No credential is ever written into the repo or into a `*.tfvars` file.
* Rotating the OneAPI client secret is a one-field change in the HCP
  workspace; nothing in this repo moves.
* The GitHub Action only ever holds the HCP API token, never a Zscaler
  credential.

### 3.3 End-to-end data flow (what happens on a PR)

```
   Engineer                GitHub                HCP Terraform               Zscaler
   --------                ------                --------------              -------

  edit YAML
  in policies/
       |
       v
   git push  --->  PR opened  --->  zscaler-plan.yml
                                         |
                                         |  upload-configuration (speculative)
                                         v
                                    HCP receives tarball of "live/" + "../policies/"
                                         |
                                         |  terraform init + plan
                                         v
                                    locals.tf reads YAML -> for_each modules
                                         |
                                         |  plan computed; provider does NOT call Zscaler
                                         v
                                    plan summary + run URL
                                         |
                                         v
                                    Action posts comment on PR
                                    (e.g. "+3 ~1 -0, open run")

  reviewer
  approves
       |
       v
   merge to main  --->  zscaler-apply.yml
                                         |
                                         |  upload + create-run (not speculative)
                                         |  + apply-run --auto-apply
                                         v
                                    HCP runs apply; provider uses
                                    ZSCALER_CLIENT_ID/SECRET to call OneAPI ----------> ZIA / ZPA
                                                                                              |
                                                                                       state stored
                                                                                       in HCP workspace
```

A few things worth highlighting:

* Plan runs are **speculative** — they never touch Zscaler. They prove the
  YAML parses and that the resulting resource graph is sane.
* State lives in HCP, not in the repo. The repo only has *desired state*
  (YAML) and *how to compute it* (HCL).
* Drift (someone editing in the console) shows up as a plan diff on the
  next PR. You can either accept it into YAML or `terraform apply` to
  revert it. (A nightly drift-check workflow is in the roadmap.)

### 3.4 Policy flow — ZIA

Same pattern for all three ZIA object types. Walkthrough using URL filtering:

```
policies/zia/url-filtering/block-social-media.yaml
        |
        |   loaded by:
        v
live/locals.tf
        local.zia_url_filtering =
          { "block-social-media" => yamldecode(...) , ... }
        |
        |   consumed by:
        v
live/zia_url_filtering.tf
        module "zia_url_filtering" {
          for_each = local.zia_url_filtering
          source   = "../modules/zia/url-filtering-rule"
          name     = each.value.name
          action   = each.value.action
          ...
        }
        |
        |   resource created by:
        v
modules/zia/url-filtering-rule/main.tf
        resource "zia_url_filtering_rules" "this" { ... }
        |
        v
ZIA admin console: Policy > URL & Cloud App Control
```

YAML schema for a URL filtering rule (all keys except `name`, `order`,
`action` are optional and have sensible defaults — see the module):

```yaml
name: Block-Social-Media
order: 10
state: ENABLED           # ENABLED | DISABLED
action: BLOCK            # ALLOW | BLOCK | CAUTION | ISOLATE
protocols: [ANY_RULE]
url_categories:
  - SOCIAL_NETWORKING
  - SOCIAL_ADULT
description: Blocks general social-media browsing during business hours
```

SSL Inspection rules and Locations follow the same pattern; see the example
files already in `policies/zia/ssl-inspection/` and `policies/zia/locations/`.

### 3.5 Policy flow — ZPA

ZPA is more interesting because publishing one internal app requires four
objects that **reference each other**. The repo handles this entirely through
YAML filenames — the engineer never needs a numeric Zscaler ID.

```
policies/zpa/segment-groups/demo-iac.yaml   --->  module.zpa_segment_groups["demo-iac"]
policies/zpa/server-groups/demo-iac.yaml    --->  module.zpa_server_groups["demo-iac"]
            |                                            ^
            | app_connector_group_ids: ["7205...771161"] |  (real IDs only here,
            |                                            |   because connector groups
            v                                            |   are infrastructure that
new_servers: create zpa_application_server inline        |   pre-exists this repo)
                                                         |
policies/zpa/app-segments/demo-iac.yaml                  |
   segment_group: demo-iac    ---------------------------'
   server_groups: [demo-iac]  ---------------------------'
            |
            |   live/zpa_app_segments.tf does the wiring:
            |
            |   module "zpa_app_segments" {
            |     segment_group_id = module.zpa_segment_groups[each.value.segment_group].id
            |     server_group_ids = [for k in each.value.server_groups :
            |                          module.zpa_server_groups[k].id]
            |   }
            v
policies/zpa/access-rules/<rule>.yaml
   conditions:
     - operator: OR
       operands:
         - object_type: APP
           values: [<app-segment-id-or-name>]
         - object_type: SCIM_GROUP
           lhs: <idp-id>
           values: [<group-id>]
```

End result in the ZPA console: a new Segment Group, a new Server Group
containing the servers you declared, an Application Segment published against
the `mxd-lab` App Connector Group, and an Access Policy rule allowing a SCIM
group to reach it.

### 3.6 Tenant facts captured from the lab

These values are real for the lab tenant and used by the demo YAML:

| Item                       | Value                          |
|----------------------------|--------------------------------|
| HCP org / project / workspace | `demo-zscaler` / `zscaler-iac` / `zscaler-dev` |
| Zscaler customer ID        | `72058172784771072`            |
| App Connector Group (demo) | `mxd-lab` = `72058172784771161` (5 active connectors, Chicago) |
| Other App Connector Groups | `acgrp-azure-uscyberlab` = `72058172784771103`, `Azure Demo Tennent` = `72058172784771101` |

Pre-existing ZPA Segment Groups in the tenant (not touched by Terraform —
the demo creates its own `Demo-IaC-AppGroup` so nothing collides):
`Internal Application Group`, `MXD-AI-SEG-GRP`, `MXD-NVIDIA-GPU-SRV-SEG-GRP`,
`MXD-SVR-SEG-GROUP`, `MXD-GE-APPS`, `MXD-CREO-SEGGROUP`, `MXD-DMZ-SEGGROUP`,
`MXD-ALLSUBNETS-SEGGROUP`, `MxD-AZL-Net-SegmentGroup`, `MXDVMENG01_SEG_GRP`,
`Azure uscyberlab Demo ASG`, `CIM Line Subnet`.

---

## 4. How to deploy a policy (operator quick reference)

1. `git checkout -b feature/<short-name>`
2. Add or edit **one** YAML file under the right `policies/<product>/<type>/`
   folder. Filename (without `.yaml`) becomes the Terraform resource key —
   keep it short, lowercase, no spaces.
3. `git push` and open a PR against `main`.
4. The `zscaler-plan` check runs in ~1–2 minutes and posts a comment with
   the plan summary and a link to the HCP run. **Read it.** Confirm the
   resource counts match what you expect.
5. Request one reviewer. On approval, merge.
6. `zscaler-apply` runs on `main`, creates the HCP run, and auto-applies.
   The change is live in the Zscaler console within ~1 minute.

If you need to undo a change: `git revert <merge-commit>` and open another
PR. Same flow, in reverse.

---

## 5. Roadmap mapping (from the deck)

| Milestone        | What lives in this repo today                                                                 |
|------------------|----------------------------------------------------------------------------------------------|
| M1 Foundation    | URL filtering + Locations modules, plan/apply workflows, single-reviewer gate                |
| M2 Expansion     | SSL inspection module, full ZPA stack (segment-group / server-group / app-segment / access-policy), reference-by-name wiring |
| M3 Migration     | Bulk-import existing console objects via `zscaler-terraformer`, nightly drift-detection workflow (not yet implemented) |
