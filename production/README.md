# Production deployment configuration

This folder contains the production deployment files. The planned production
host is an Ubuntu Azure VM, but the database is **not Azure Database for
PostgreSQL**. PostgreSQL runs as a Docker container on the same VM as the
backend and stores its files in a persistent Docker volume.

- GitLab builds frontend and backend images and pushes them to Azure Container
  Registry (ACR).
- Docker Compose on the VM pulls those images.
- PostgreSQL runs locally on the VM in a private Compose network.
- Nginx serves the website over HTTPS. Certbot on the VM obtains certificates
  and renews them automatically.
- The frontend Nginx container proxies `/api/` requests to the backend container.

```text
production/
├── .env.example       # Safe template; copy to .env.prod on the VM
├── nginx/
│   └── default.conf.template # HTTPS reverse proxy
├── docker-compose.yml # Frontend, backend, local PostgreSQL, HTTPS
├── database/
│   ├── schema.sql
│   └── create-app-roles.sql
└── README.md          # This setup and operations guide
```

The database and uploaded product images are stored in Docker volumes on the
VM. Back them up regularly to storage outside the VM. The SQL files in
`production/database/` are the production initialization copies of
`backend/database/`; keep them synchronized when changing the database schema.

## 1. Azure resources

Create:

1. An Azure Container Registry (Basic is enough to start).
2. An Ubuntu Server 22.04 or 24.04 LTS VM with a static public IP.
3. A DNS `A` record for your domain pointing to that public IP.

In the VM's Network Security Group allow inbound:

- TCP 22 only from your own IP address.
- TCP 80 and 443 from the internet.

Do **not** open ports 4000 or 5432. The Compose file does not publish either
port on the host.

## 2. Configure GitLab to publish images

In **GitLab → Settings → CI/CD → Variables**, add:

- `ACR_NAME`: the registry name only, without `.azurecr.io`.
- `AZURE_ACR_USERNAME`: an Azure service-principal client ID with the `AcrPush`
  role on this registry.
- `AZURE_ACR_PASSWORD`: that service principal's secret.
- `GITLAB_API_TOKEN`: a protected project access token with `api` scope and
  Maintainer role, used by CI to read MR labels and create version tags.

Mark credentials **Masked** and **Protected**. Protect the `main` branch and
version tags (`v*`), and allow the project access token's Maintainer account to
create protected version tags.
Create the service principal with only the registry-scoped `AcrPush` role; do
not enable ACR's admin account for this.

For example, from Azure CLI on your admin workstation, create a push identity
scoped to the registry:

```bash
ACR_ID=$(az acr show --name <ACR_NAME> --query id --output tsv)
az ad sp create-for-rbac \
  --name gitlab-raacase-acr-push \
  --role AcrPush \
  --scopes "$ACR_ID"
```

Save the returned `appId` as `AZURE_ACR_USERNAME` and `password` as
`AZURE_ACR_PASSWORD` in GitLab. Do not put this output in the repository.

### Choose the version bump on each merge request

Create these three **scoped GitLab project labels** under **Manage → Labels**:

- `semver::major` — incompatible change; from `v1.1.1`, release `v2.0.0`.
- `semver::minor` — backward-compatible feature; from `v1.1.1`, release `v1.2.0`.
- `semver::patch` — backward-compatible fix; from `v1.1.1`, release `v1.1.2`.

The MR author or reviewer selects exactly one label before merging to `main`.
The shared `semver` scope makes the labels alternatives. CI reads the merged
MR's label, increments the latest Git version tag, creates the next `vMAJOR.MINOR.PATCH`
tag, and publishes both Docker images with that version and the commit-SHA tag.
`GITLAB_API_TOKEN` must be a protected CI/CD variable; its project access token
needs the `api` scope and Maintainer role so it can create protected version
tags. The tag is created before building; if a pipeline retry happens, CI
reuses the version tag already pointing at that commit.

Use the resulting image version in `.env.prod` to deploy and roll back. Never
move or reuse a released version tag for different code.

### Release and image data flow

```mermaid
flowchart TD
    A[Reviewer selects semver::major, minor, or patch] --> B[Merge MR into main]
    B --> C[GitLab CI starts on main]
    C --> D[Release job reads MR label and latest vX.Y.Z tag]
    D --> E[Calculate next version and create Git tag]
    E --> F[Pass IMAGE_TAG to image jobs]
    F --> G[Build frontend and backend Docker images]
    G --> H[Push both version-tagged images and commit-SHA tags to ACR]
    H --> I[Set IMAGE_TAG in production .env.prod]
    I --> J[Compose pulls images and deploys]
    J --> K[For rollback, restore previous IMAGE_TAG and redeploy]
```

## 3. Prepare the VM

SSH into the VM and install Docker Engine and its Compose plugin using
[Docker's official Ubuntu instructions](https://docs.docker.com/engine/install/ubuntu/).
Add your SSH user to the `docker` group if you want to run Compose without
`sudo`; membership in that group grants root-equivalent access. Reconnect after
adding it.

Attach a system-assigned managed identity to the VM and grant that identity the
registry-scoped `AcrPull` role on the ACR.

For example, run these Azure CLI commands from an administrator workstation
after setting the resource-group, VM, and registry names:

```bash
az vm identity assign --resource-group <RESOURCE_GROUP> --name <VM_NAME>
VM_ID=$(az vm identity show --resource-group <RESOURCE_GROUP> --name <VM_NAME> --query principalId --output tsv)
ACR_ID=$(az acr show --name <ACR_NAME> --query id --output tsv)
az role assignment create \
  --assignee-object-id "$VM_ID" \
  --assignee-principal-type ServicePrincipal \
  --role AcrPull \
  --scope "$ACR_ID"
```

Install the Azure CLI using
[Microsoft's Ubuntu instructions](https://learn.microsoft.com/cli/azure/install-azure-cli-linux),
then authenticate Docker to ACR with the VM identity:

```bash
az login --identity
az acr login --name <ACR_NAME>
```

You do not have to clone the repository or upload application source code to
the VM. Upload the complete `production/` folder to the VM; it contains the
Compose file, Nginx configuration, database initialization files, and this
guide. For example, from your development computer:

```bash
ssh <VM_USER>@<VM_IP> "mkdir -p ~/raacase"
scp -r production <VM_USER>@<VM_IP>:~/raacase/
```

On the VM, verify the hidden template file was uploaded, then enter the folder:

```bash
cd ~/raacase/production
ls -la
```

The VM pulls frontend and backend images from ACR; those source files do not
need to be on the VM.

## 4. Create the production environment file

```bash
cp .env.example .env.prod
chmod 600 .env.prod
openssl rand -hex 32
```

Generate three separate random secrets and put them in
`DB_ADMIN_PASSWORD`, `DB_PASSWORD`, and `DB_MIGRATION_PASSWORD`. Fill in the
ACR host, the exact commit SHA from the successful pipeline, your domain,
`LETSENCRYPT_EMAIL`, and the admin and SMTP values. `SMTP_PASS` must be a Google
App Password if using Gmail. Keep `.env.prod` only on the VM; never commit or
paste its contents into GitLab logs.

Before starting Compose, point the domain's DNS `A` record to the VM's public
IP, confirm inbound port 80 is allowed, and obtain the first TLS certificate.
Port 80 must not already be in use:

```bash
sudo apt update
sudo apt install -y certbot
sudo certbot certonly --standalone \
  --domain <DOMAIN_NAME> \
  --email <LETSENCRYPT_EMAIL> \
  --agree-tos \
  --no-eff-email
```

Replace the placeholders with the values from `.env.prod`. This stores
certificates under `/etc/letsencrypt/` on the VM; Compose mounts them read-only
into Nginx. Do not upload certificate private keys into the `production/`
folder.

Nginx occupies port 80 while running, so configure Certbot's automatic
standalone renewals to stop and restart the named Nginx container:

```bash
sudo mkdir -p /etc/letsencrypt/renewal-hooks/pre /etc/letsencrypt/renewal-hooks/post
sudo tee /etc/letsencrypt/renewal-hooks/pre/10-stop-raacase-nginx >/dev/null <<'EOF'
#!/bin/sh
if [ "$(docker inspect --format='{{.State.Running}}' raacase-nginx 2>/dev/null)" = "true" ]; then
  touch /run/raacase-nginx-was-running
  docker stop raacase-nginx
fi
EOF
sudo tee /etc/letsencrypt/renewal-hooks/post/10-start-raacase-nginx >/dev/null <<'EOF'
#!/bin/sh
if [ -f /run/raacase-nginx-was-running ]; then
  docker start raacase-nginx
  rm -f /run/raacase-nginx-was-running
fi
EOF
sudo chmod +x /etc/letsencrypt/renewal-hooks/pre/10-stop-raacase-nginx \
  /etc/letsencrypt/renewal-hooks/post/10-start-raacase-nginx
sudo systemctl enable --now certbot.timer
```

The backend connects to the local Compose service `db` on port 5432 using the
restricted `project_raa_app` database role. `DB_HOST=db` is an internal Docker
hostname; it is not `localhost` and is not an Azure database endpoint. Port
5432 is not published to the internet or the VM host. The schema and database
roles are initialized on the first start. Since this is production, TypeORM
schema synchronization is off; apply future schema changes using reviewed
database migrations.

## 5. Start and verify the site

Ensure the DNS record has propagated and points to this VM. Then run:

```bash
docker compose --env-file .env.prod -f docker-compose.yml exec -T db \
  sh -c 'PGPASSWORD="$DB_MIGRATION_PASSWORD" psql -v ON_ERROR_STOP=1 -U project_raa_migrator -d project_raa' \
  < database/migrations/001-create-admin-accounts.sql
docker compose --env-file .env.prod -f docker-compose.yml config --quiet
docker compose --env-file .env.prod -f docker-compose.yml pull
docker compose --env-file .env.prod -f docker-compose.yml up -d
docker compose --env-file .env.prod -f docker-compose.yml ps
docker compose --env-file .env.prod -f docker-compose.yml logs --tail=100 backend
sudo certbot renew --dry-run
```

The SQL migration is safe to run on a new or existing database. On first backend
start, the service creates the single admin account from `ADMIN_USERNAME`,
`ADMIN_PASSWORD`, and `ADMIN_EMAIL` in `.env.prod`; the password is stored as a
scrypt hash. Later environment password changes do not replace the stored admin
password. Admin sign-in still requires the emailed one-time code.

Check `https://<DOMAIN_NAME>` in a browser and
`https://<DOMAIN_NAME>/api/health` for the API health response.

## 6. Deploy a later release

Merge the release MR into `main` and wait for both image jobs to pass. From
your development computer, upload the updated `production/` folder again:

```bash
scp -r production <VM_USER>@<VM_IP>:~/raacase/
```

On the VM, refresh the ACR login:

```bash
az login --identity
az acr login --name <ACR_NAME>
```

Update `IMAGE_TAG` in `.env.prod` to the image version selected on the MR
(for example, `v1.1.1`) after both image jobs succeed, then run:

```bash
docker compose --env-file .env.prod -f docker-compose.yml pull
docker compose --env-file .env.prod -f docker-compose.yml up -d
```

Keep the previous release tag so you can set `IMAGE_TAG` back to it and run
`up -d` to roll back the application images.

## 7. Back up the database

Make regular database backups and copy them off the VM. For example, from the
`production/` directory on the VM:

```bash
docker compose --env-file .env.prod -f docker-compose.yml exec -T db \
  sh -c 'PGPASSWORD="$POSTGRES_PASSWORD" pg_dump -U postgres -d project_raa' \
  > "project_raa-$(date +%F-%H%M).sql"
```

Also back up `project-raa-uploads` if product images are uploaded through the
admin page. Docker volumes survive container recreation, but they are not a
backup if the VM or its disk is lost.
