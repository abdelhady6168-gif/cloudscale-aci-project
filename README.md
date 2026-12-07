# CloudScale – Project 2: Infrastructure as Code with Terraform and Azure ACI

**Course:** Cloud Computing & DevOps Engineering
**Instructor:** M.Sc. Abdelhakim Rashid

## 1. Authors

| Name | Student ID | GitHub |
|---|---|---|
| Abdulhadi Fathi | 5197 | [abdelhady6168-gif](https://github.com/abdelhady6168-gif) |
| Yahya Alfatori | 5196 | [yahya05ly](https://github.com/yahya05ly) |

## 2. Project Description

CloudScale is a startup that needs to deploy a containerized web application to Azure.
In this project we:

1. Built a Docker image for a simple web page (nginx) that shows our names
2. Pushed the image to Docker Hub as a public image: `yahya05ly/cloudscale-app:latest`
3. Wrote Terraform code that creates an **Azure Container Instance (ACI)** with a public IP and a DNS name
4. Stored the Terraform state remotely in an Azure Storage Account
5. Automated everything with **GitHub Actions**: `terraform plan` on every Pull Request and `terraform apply` on every push to `main`
6. Added a **manual approval gate** (GitHub Environment `production`), so nothing is deployed until a reviewer approves

**Live URL (when deployed):** http://abdulhadi-yahya-proj2-5197.denmarkeast.azurecontainer.io

## 3. Architecture

```mermaid
flowchart LR
    subgraph DEV["Developers"]
        Y["Yahya<br/>app/index.html + Dockerfile"]
        A["Abdulhadi<br/>Terraform files + workflow"]
    end

    subgraph GH["GitHub"]
        REPO["Repository<br/>cloudscale-aci-project"]
        PR["Pull Request"]
        ACT["GitHub Actions<br/>terraform.yml"]
        SEC["GitHub Secrets<br/>AZURE_CLIENT_ID / SECRET<br/>TENANT_ID / SUBSCRIPTION_ID"]
        ENV["Environment: production<br/>Required reviewer"]
    end

    HUB["Docker Hub<br/>yahya05ly/cloudscale-app:latest"]

    subgraph AZ["Azure (Denmark East)"]
        subgraph STATE["abdulhadi-yahya-tfstate-rg"]
            SA["Storage Account<br/>tfstatea2a19e63<br/>container: tfstate"]
        end
        subgraph RG["abdulhadi-yahya-proj2-aci-rg"]
            ACI["Container Instance<br/>abdulhadi-yahya-aci<br/>nginx on port 80<br/>Public IP + DNS label"]
        end
    end

    USER["Browser"]

    Y -- "docker build / push" --> HUB
    Y -- "git push" --> REPO
    A -- "git push" --> REPO
    REPO --> PR
    PR -- "on pull_request: plan" --> ACT
    REPO -- "on push to main: apply" --> ACT
    SEC --> ACT
    ENV -- "manual approval" --> ACT
    ACT -- "Terraform (service principal)" --> RG
    ACT <-- "read/write state" --> SA
    ACI -- "pulls image" --> HUB
    USER -- "http://...azurecontainer.io" --> ACI
```

**Components**

| Component | Purpose |
|---|---|
| Docker image (nginx:alpine) | Serves our `index.html` on port 80 |
| Docker Hub | Public registry that Azure pulls the image from |
| Resource group `abdulhadi-yahya-proj2-aci-rg` | Holds the container instance |
| Container instance `abdulhadi-yahya-aci` | Runs the container with a public IP and DNS label |
| Resource group `abdulhadi-yahya-tfstate-rg` + storage account | Remote Terraform state (shared by us and GitHub Actions) |
| Service principal `cloudscale-gh-actions` | Lets GitHub Actions log in to Azure |
| GitHub Environment `production` | Manual approval before `terraform apply` |

All Azure resources are tagged with `Project = "Project2"`, `Environment = "production"`, `StudentName = "Abdulhadi Fathi, Yahya Alfatori"`.

## 4. Repository Structure

```
cloudscale-aci-project/
├── app/
│   ├── Dockerfile          # nginx image with our page
│   └── index.html          # web page with our names
├── providers.tf            # azurerm provider + remote backend
├── variables.tf            # 5 variables
├── main.tf                 # resource group + container instance + tags
├── outputs.tf              # 4 outputs
├── .terraform.lock.hcl     # provider version lock
├── .gitignore              # excludes state files and .terraform/
├── .github/workflows/
│   └── terraform.yml       # CI/CD pipeline
├── screenshots/            # the 8 required screenshots
└── README.md
```

## 5. Docker Image – Build and Push

**Dockerfile** (`app/Dockerfile`):

```dockerfile
FROM nginx:alpine
COPY index.html /usr/share/nginx/html/index.html
EXPOSE 80
```

- `FROM nginx:alpine` – small web server image
- `COPY` – puts our page where nginx serves files from
- `EXPOSE 80` – documents that the app listens on port 80

**Build, test and push:**

```bash
cd app
docker build --platform linux/amd64 -t yahya05ly/cloudscale-app:latest .
docker run -d -p 8080:80 --name cloudscale-test yahya05ly/cloudscale-app:latest
# open http://localhost:8080 to test, then:
docker rm -f cloudscale-test
docker login
docker push yahya05ly/cloudscale-app:latest
```

`--platform linux/amd64` makes sure the image runs on Azure's Linux machines. The Docker Hub repository is set to **Public** so Azure can pull it without a password.

## 6. Terraform Setup

### 6.1 Remote state storage (one time, Azure Cloud Shell)

```bash
az group create --name abdulhadi-yahya-tfstate-rg --location denmarkeast \
  --tags Project=Project2 Environment=production
STORAGE_ACCOUNT_NAME="tfstate$(openssl rand -hex 4)"
az storage account create --name $STORAGE_ACCOUNT_NAME --resource-group abdulhadi-yahya-tfstate-rg \
  --location denmarkeast --sku Standard_LRS --encryption-services blob
az storage container create --name tfstate --account-name $STORAGE_ACCOUNT_NAME
```

### 6.2 Files

| File | What it contains |
|---|---|
| `providers.tf` | `azurerm` provider (~> 3.0) and the `azurerm` backend pointing to the storage account above (`key = project2.tfstate`) |
| `variables.tf` | `location`, `name_prefix`, `student_name`, `docker_image`, `dns_label` |
| `main.tf` | `locals` with the 3 tags, `azurerm_resource_group`, `azurerm_container_group` (Linux, public IP, DNS label, 0.5 CPU, 1.5 GB, port 80, restart Always) |
| `outputs.tf` | `resource_group_name`, `container_public_ip`, `container_fqdn`, `app_url` |

### 6.3 Commands

```bash
terraform init       # downloads the provider and connects to the remote state
terraform validate   # checks the syntax
terraform plan       # shows what will be created (2 resources)
terraform apply      # creates them (type yes)
terraform destroy    # deletes them to save credit
```

## 7. GitHub Actions Workflow

File: `.github/workflows/terraform.yml`

| Part | What it does |
|---|---|
| `on: pull_request` (main, `**.tf`) | Runs the **Terraform Plan** job when a PR changes Terraform files |
| `on: push` (main, `**.tf`) | Runs the **Terraform Apply** job after a merge to main |
| `env: ARM_*` | Reads the 4 Azure secrets so Terraform can log in as the service principal |
| `permissions: pull-requests: write` | Lets the workflow post the plan as a PR comment |
| Job `terraform-plan` | checkout → setup Terraform → `init` → `validate` → `plan` → comment the plan on the PR |
| Job `terraform-apply` | `environment: production` → **waits for manual approval** → `init` → `apply -auto-approve` |

**Secrets used:** `AZURE_CLIENT_ID`, `AZURE_CLIENT_SECRET`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`
(created from a service principal with `az ad sp create-for-rbac --role Contributor`).

**Manual approval:** the `production` environment has *Required reviewers = abdelhady6168-gif*, and administrators cannot bypass it. The apply job stays in "Waiting" until the reviewer clicks **Review deployments → Approve and deploy**.

## 8. Screenshots

### 1. Docker image build successful
![Docker build](screenshots/1-docker-build.png)

### 2. Docker image pushed to Docker Hub
![Docker Hub](screenshots/WhatsApp%20Image%202026-12-08%20at%2000.19.19.jpeg)

### 3. terraform plan output
![Terraform plan](screenshots/3-terraform-plan.png)

### 4. terraform apply output
![Terraform apply](screenshots/4-terraform-apply.png)

### 5. GitHub Actions – successful plan on the Pull Request
![PR plan](screenshots/WhatsApp%20Image%202026-12-08%20at%2000.19.20.jpeg)

### 6. GitHub Actions – approved apply
![Approved apply](screenshots/6-approved-apply.png)
![Approval](screenshots/6a-approval.png)
![Environment protection](screenshots/6b-environment.png)

### 7. Web app running in the browser
![Web app](screenshots/7-web-app.png)
![Web app after pipeline deploy](screenshots/7b-web-app-pipeline.png)

### 8. Azure Portal – resource group and resources
![Azure portal](screenshots/8-azure-portal.png)
![Azure tags](screenshots/8b-azure-tags.png)

## 9. Step-by-Step Solution

**Step 1 – Repository (Abdulhadi)**
Created the GitHub repo, invited Yahya as a collaborator, added `.gitignore` (excludes `.terraform/`, `*.tfstate`, `*.tfvars`) and a first README.

**Step 2 – Web app and Docker image (Yahya)**
Wrote `app/index.html` showing both names, wrote the `Dockerfile`, built and tested the image locally on port 8080, then pushed it to Docker Hub as a public image.

**Step 3 – Region check (Abdulhadi)**
Registered the `Microsoft.ContainerInstance` provider and compared the regions where ACI is available with the regions our student subscription allows. We chose **Denmark East**.

**Step 4 – Remote state (Abdulhadi)**
Created `abdulhadi-yahya-tfstate-rg`, a storage account and a `tfstate` container so the state is shared between us and GitHub Actions.

**Step 5 – Terraform code (Abdulhadi)**
Wrote `providers.tf`, `variables.tf`, `main.tf` and `outputs.tf`, ran `terraform init` and `terraform validate`, and set `docker_image` to `yahya05ly/cloudscale-app:latest`.

**Step 6 – First deploy from Cloud Shell (Abdulhadi)**
`terraform plan` showed **2 to add**. `terraform apply` created the resource group and the container instance. The site opened at the `app_url` output and the portal showed the container *Running* with all 3 tags. Then we committed the files and ran `terraform destroy` to save credit.

**Step 7 – CI/CD setup (Abdulhadi)**
Created the service principal, added the 4 secrets, created the `production` environment with a required reviewer (bypass disabled), and pushed `.github/workflows/terraform.yml`.

**Step 8 – Pull Request test (Yahya)**
Created branch `feature/increase-memory`, changed the container memory from 1.0 to 1.5 GB, and opened PR #1. GitHub Actions ran `terraform plan` and posted the result as a PR comment (**Plan: 2 to add**).

**Step 9 – Merge and approved apply (Abdulhadi)**
Merged PR #1. The push to `main` started the apply job, which waited for approval. After **Approve and deploy**, Terraform created the resources and the site was live again, this time deployed by the pipeline.

**Step 10 – Cleanup**
Ran `terraform destroy` to remove the container and its resource group. The state storage is kept so the project can be redeployed at any time.

## 10. Repository Link

https://github.com/abdelhady6168-gif/cloudscale-aci-project
