# yc-vps

Opinionated one-shot Terraform repo for a tiny private VPS in Yandex Cloud, exposed only through Yandex API Gateway.

What it creates:

- one VPC with subnets in `ru-central1-a`, `ru-central1-b`, `ru-central1-d`;
- NAT gateway for VM outbound internet;
- ephemeral public VM IP for SSH;
- security group that allows SSH from `ssh_cidr_blocks` and HTTP from API Gateway service network;
- one Ubuntu VM with nginx installed by cloud-init;
- one API Gateway attached to the VPC and proxying all paths to the VM private IP and `api_backend_port`.

## Run

Prerequisites: `terraform`, `yc`, active Yandex Cloud billing account, and a `yc` profile with cloud/folder configured.

```bash
yc init
make up
make curl
```

`make` uses the repo-local `terraform.rc`, so Terraform provider installation goes through the Yandex Cloud mirror without editing your home directory.

SSH key resolution is intentionally one-shot:

- by default `make up` reads `~/.ssh/id_ed25519.pub`;
- or pass a key inline: `make up SSH_PUBLIC_KEY="ssh-ed25519 AAAA..."`;
- or pass another key file: `make up SSH_PUBLIC_KEY_FILE=$HOME/.ssh/id_rsa.pub`;
- or set `ssh_public_key` in `terraform.tfvars`.

Terraform auth is intentionally taken from the local `yc` profile by the Makefile:

```bash
YC_TOKEN=$(yc iam create-token)
YC_CLOUD_ID=$(yc config get cloud-id)
YC_FOLDER_ID=$(yc config get folder-id)
```

The main output is `gateway_url`. Open it or call:

```bash
curl "$(terraform output -raw gateway_url)/healthz"
```

SSH:

```bash
ssh ubuntu@$(terraform output -raw vm_public_ip)
```

## Configure

Default VM shape:

- platform: `standard-v4a`;
- vCPU: `2`;
- guaranteed vCPU share: `100%`;
- RAM: `8 GB`;
- boot disk: `20 GB network-ssd`;
- preemptible: `true`.
- public SSH: enabled;
- API Gateway backend port: `8080`.

To override defaults:

```bash
cp terraform.tfvars.example terraform.tfvars
terraform apply
```

API Gateway routes traffic to nginx on the VM private IP and `api_backend_port`. To change it:

```hcl
api_backend_port = 3000
```

SSH is public-IP based. For production use, restrict it to your public IP:

```hcl
ssh_cidr_blocks = ["YOUR_PUBLIC_IP/32"]
```

## Destroy

```bash
make destroy
```

Note: API Gateway VPC connectivity creates serverless networking inside Yandex Cloud. If the VPC remains "not empty" after gateway deletion, check it with:

```bash
yc serverless network get-used "$(terraform state show -no-color yandex_vpc_network.this | awk '$1 == "id" && $2 == "=" { gsub(/"/, "", $3); print $3; exit }')"
```

`make destroy` triggers cleanup for obsolete serverless network usage before retrying VPC deletion.
