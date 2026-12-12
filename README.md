# Windows Package Repository Lab (Chocolatey)

> **This repository is archived.** The lab now lives in [`aws-tf-ec2-labs/chocolatey`](https://github.com/hf-monteiro/aws-tf-ec2-labs/tree/main/chocolatey), together with the other EC2 labs and one shared set of modules.

[![CI](https://github.com/hf-monteiro/aws-tf-chocolatey/actions/workflows/ci.yml/badge.svg)](https://github.com/hf-monteiro/aws-tf-chocolatey/actions/workflows/ci.yml)

Terraform lab for deploying a self-hosted Chocolatey NuGet package repository on AWS. Provisions a Windows EC2 instance with a data volume; its user data script installs IIS and the Chocolatey.Server web application.

## Architecture

```mermaid
flowchart TD
    subgraph VPC["VPC (cidr_blocks, default 172.31.0.0/16)"]
        subgraph SG["Security Group"]
            EC2["EC2 Windows Server\nChocolatey.Server\n(IIS web app)\nuser_data bootstrap"]
        end
        CLIENT["Choco Clients\n(Windows hosts in the VPC)"]
    end

    CLIENT -- "HTTP 80\nchoco install/push" --> EC2
    OPS["Operator"] -- "RDP 3389\n(0.0.0.0/0, lab only)" --> EC2
    EC2 --> PROFILE["Instance profile\n(existing IAM role: var.ec2_role)"]
    EC2 --- EBS["EBS data volume\n50 GB"]

    subgraph "Chocolatey.Server"
        IIS["IIS Site\nChocolateyServer"]
        PKG["C:\\tools\\chocolatey.server\nApp_Data\\Packages\n(.nupkg files)"]
        CFG["Web.config\n(API key + auth)"]
    end

    EC2 --- IIS & PKG & CFG
```

The security group allows RDP from anywhere and all traffic from `cidr_blocks`, so the repository is reachable only from inside the VPC. Restrict the RDP rule before using this outside a lab.

The instance profile wraps an IAM role that must already exist; Terraform does not create it. The stack also launches a second instance, `<name>-network-interface`, attached to a separately created network interface.

## Repository Structure

```
├── chocolatey-repository/
│   ├── main.tf                  # Security group, instance profile, EC2 instances, EBS volume
│   ├── user_data.tpl            # Bootstrap: installs IIS + Chocolatey.Server
│   ├── variables.tf             # Input variables
│   ├── outputs.tf               # Output values
│   ├── versions.tf              # Terraform and provider versions
│   ├── assume_role_policy.json  # EC2 trust policy (not used by main.tf)
│   └── policy_s3_bucket.json    # S3 policy (not used by main.tf)
└── modules/
    ├── ec2_instance/            # EC2 module
    ├── ec2_role/                # IAM role module (not used by main.tf)
    └── sg_security_group/       # Security group module
```

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) 1.5 or later
- [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html) configured
- Existing VPC with at least one subnet
- An Amazon-owned Windows Server AMI ID (the AMI lookup filters on `owners = ["amazon"]`)
- An existing IAM role for the instance profile

## Variables to Update

All variables have placeholder defaults in `chocolatey-repository/variables.tf`.

| Variable | Description |
|----------|-------------|
| `vpc_id` | Target VPC ID |
| `subnet_id` | Subnet ID for EC2 placement |
| `availability_zone` | Availability zone of that subnet (the data volume is created there) |
| `private_ip` | Fixed private IP for the instance, inside the subnet |
| `image_id` | Windows Server AMI ID |
| `key_name` | EC2 key pair name (used to decrypt the Windows password) |
| `ec2_role` | Name of the existing IAM role for the instance profile |
| `cidr_blocks` | VPC CIDR allowed full access to the instance |
| `instance_type` | Instance type (default `t3.large`) |
| `name` | Name tag for the instance and security group |
| `region` | AWS region |

## Usage

```shell
cd chocolatey-repository
terraform init
terraform plan
terraform apply
```

## Post-Deployment

On first boot, `user_data.tpl`:

- formats the 50 GB data volume and renames the computer to `chocolatey-repository`
- installs Chocolatey, IIS and the `chocolatey.server` package
- creates an IIS site called **ChocolateyServer** at `C:\tools\chocolatey.server` and stops the default website
- turns off Windows Firewall and configures WinRM with Ansible's remoting script

Chocolatey.Server ships with a default API key in `Web.config`; change it before anyone else can reach the server.

**Push a package to the repository:**
```powershell
choco push MyPackage.1.0.0.nupkg --source="http://<EC2_PRIVATE_IP>/chocolatey" --api-key="<your-api-key>"
```

**Register the repository on choco clients:**
```powershell
choco source add -n=MyRepo -s="http://<EC2_PRIVATE_IP>/chocolatey"
choco install <package-name>
```

## License

Released under the [MIT License](LICENSE). The modules `modules/ec2_instance` and `modules/sg_security_group` are adapted from [terraform-aws-modules](https://github.com/terraform-aws-modules) and remain under the Apache License 2.0; see the `LICENSE` file in each module folder.
