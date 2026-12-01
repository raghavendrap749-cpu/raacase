# Raacase

Raacase is a phone-case storefront with a React shopping experience and a NestJS
API. The application includes a product catalogue, customer accounts and saved
carts, and an admin area for managing products and inventory.

## Features

- Browse products, filter the catalogue, and view product details.
- Add products and model variants to a cart; signed-in customers can keep their
  cart across sessions.
- Register and sign in with email verification.
- Manage products, stock, and product images through the admin area.
- Send customer enquiries through the contact form.
- Store application data in PostgreSQL and product uploads in a persistent
  Docker volume.

Online payments and order fulfilment are not currently part of the application.

## Technology

- **Frontend:** React, Vite, and Nginx
- **API:** NestJS, TypeORM, and Node.js
- **Database:** PostgreSQL
- **Deployment:** Docker Compose; GitLab CI publishes images to Azure Container
  Registry

## Run locally

### Requirements

- Docker Desktop or Docker Engine with the Compose plugin
- Git

### Start the application

From the repository root, copy the example environment file and replace the
database placeholders with three different, strong secrets:

```powershell
Copy-Item .env.example .env
```

Then build and start the services:

```sh
docker compose up --build
```

Open the storefront at [http://localhost:5173](http://localhost:5173). The API
is available at [http://localhost:4000/api](http://localhost:4000/api), and its
health endpoint is `/api/health`.

The local database is exposed only on `127.0.0.1:5432`. Compose stores database
files and uploaded product images in named Docker volumes. To stop the
services, run `docker compose down`; this keeps the volumes. To also erase the
local database and uploaded files, run `docker compose down --volumes`.

### Configure email and the admin account

Set `ADMIN_USERNAME`, `ADMIN_PASSWORD`, and `ADMIN_EMAIL` in `.env` to
initialize the admin account. Set `SMTP_USER` and `SMTP_PASS` to a Gmail address
and its Google App Password to enable email verification and contact messages.
Set `CONTACT_RECIPIENT` if contact messages should go to a different inbox.

Keep `.env` private. The committed `.env.example` is a template and should
contain placeholders only.

## Checks

Run the frontend cart tests and lint:

```sh
node --test frontend/src/data/cartUtils.test.js
npm --prefix frontend run lint
```

Build both applications:

```sh
npm --prefix frontend run build
npm --prefix backend run build
```

## Project layout

```text
backend/       NestJS API, database schema, and migrations
frontend/      React storefront and Nginx configuration
production/    Production Compose, database copies, and deployment guide
scripts/       GitLab release automation
.gitlab/       GitLab CI jobs and merge request template
docker-compose.yml
               Local development stack
```

## Production and releases

Production setup, backups, deployment, and rollback instructions are in
[`production/README.md`](production/README.md).

For releases, the GitLab pipeline runs on `main`. Select one `semver::major`,
`semver::minor`, or `semver::patch` label on the merge request. CI calculates
the next version, builds frontend and backend images, and publishes them to
Azure Container Registry. Deployment to the production VM is a separate manual
step.

## API and backend details

See [`backend/README.md`](backend/README.md) for API routes, authentication,
database roles, and backend configuration.
