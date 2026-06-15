# 🤖 FieldOps AI

**FieldOps AI** is an enterprise-ready, AI-powered Telegram chatbot designed for orchestrating field technician workflows, registering hardware installations (such as GPS units), and automatically generating technical reports.

Built with **n8n** as the orchestrator, **PostgreSQL** as the transactional and state database, and **Docker** for containerized local development, the platform leverages OpenAI's **GPT-4o-mini** to dynamically enrich telemetry data and draft delivery documentation for technicians in the field.

---

## 🛠️ Tech Stack

*   **Orchestration & Workflow Automation:** [n8n (Self-Hosted)](https://n8n.io/)
*   **Database & Session Management:** [PostgreSQL 15](https://www.postgresql.org/)
*   **Large Language Model:** [OpenAI GPT-4o-mini](https://openai.com/)
*   **Infrastructure & Containerization:** [Docker](https://www.docker.com/) & [Docker Compose](https://docs.docker.com/compose/)
*   **API Gateways & Tunnels:** [Ngrok](https://ngrok.com/) (for secure local webhook exposing)
*   **Messaging Interface:** [Telegram Bot API](https://core.telegram.org/bots)

---

## 📐 Architecture

FieldOps AI is designed as a lightweight, concurrent event-driven system. It centers around three structural patterns:

```
[Telegram Bot] ──(Webhook)──> [n8n Trigger] ──> [Main Router]
                                                    │
             ┌──────────────────────────────────────┴──────────┐
             ▼ (State Switch)                                  ▼ (System Commands)
   [State FSM Evaluation]                                 [/start | /cancel]
             │                                                 │
             ▼ (Session JSONB Read/Write)                      ▼ (Reset Session)
       [PostgreSQL DB] <───────────────────────────────────────┘
             │
      (GPS Validated)
             ▼
     [SQL Insert Installation]
             │
             ▼
    [OpenAI Native Node] ──(gpt-4o-mini)──> [Dynamic Tech Report]
             │
             └───────(Send Message)───────> [Telegram Final Output]
```

### 1. Single Entrypoint Pattern
Telegram limits each bot token to a single registered webhook. FieldOps AI resolves this limitation by funneling all inbound text messages, slash commands, and inline button callback clicks through a unified **Telegram Trigger**. 

Immediately after reception, inputs are normalized and routed by the **Enrutador Principal (Main Router)** node. This switch delegates paths internally:
*   Route 0: System initialization (`/start` command).
*   Route 1: Workflow start via interactive buttons (`nueva_instalacion`).
*   Route 2: Cancel operations (`cancelar`).
*   Route 3: Default handler (State machine evaluation).

### 2. Finite State Machine (FSM) with JSONB Session Store
To handle concurrent technicians without session cross-contamination or locking issues, the database holds a `tecnicos` table indexed by the technician's unique `telegram_id`.
*   **FSM States:** `IDLE`, `ESPERANDO_CLIENTE`, `ESPERANDO_PATENTE`, and `ESPERANDO_GPS`.
*   **Dynamic Payload Accumulation:** The intermediate data (e.g., client name, vehicle license plate) is progressively compiled inside a PostgreSQL `JSONB` column (`datos_temporales`) using Postgres' native `jsonb_build_object` and `||` JSON concat operations:
    ```sql
    UPDATE tecnicos 
    SET estado_sesion = 'ESPERANDO_GPS', 
        datos_temporales = datos_temporales || jsonb_build_object('patente_vehiculo', 'LKWH45') 
    WHERE telegram_id = 8605632593;
    ```
This architecture ensures zero state leaks between concurrent field engineers and provides instantaneous state recovery in case of system restarts.

### 3. OpenAI Data Enrichment
When a technician enters a valid GPS model from the list (`Coban TK303`, `Teltonika FMB920`, `Ruptela FM`, `Queclink GV300`, `Garmin GLO2`), the FSM terminates, inserting the final record into the `instalaciones` table.

Immediately after insertion, the native **OpenAI Node** is invoked with a tailored prompt. It receives the installation parameters (Client, Vehicle, GPS Model) and generates a formatted Markdown report. The report highlights technical specifications and highlights potential device/vehicle compatibility concerns.

---

## ⚡ Technical Challenges Resolved

### 1. Webhook Multi-Route Limitation
*   **Challenge:** The Telegram Bot API only allows one active webhook endpoint per bot token, making it hard to manage triggers, buttons, and text replies independently.
*   **Solution:** Built a custom routing switch right after the trigger to analyze incoming payloads and fork execution paths depending on the context, allowing a single webhook to orchestrate the entire bot.

### 2. n8n Environment Variable Restrictions
*   **Challenge:** Modern self-hosted n8n instances block access to system environment variables inside workflow expressions (e.g., `{{ $env.OPENAI_API_KEY }}`) for security reasons, resulting in `[ERROR: access to env vars denied]` warnings.
*   **Solution:** Configured the security permission explicitly within the n8n environment variables in the Docker Compose file:
    ```yaml
    environment:
      - N8N_BLOCK_ENV_ACCESS_IN_NODE=false
    ```

### 3. HTTP Request JSON Body Parsing Errors
*   **Challenge:** Implementing the OpenAI API via generic HTTP Request nodes resulted in `400 Bad Request` parsing errors due to JSON escaping limitations of the database inputs and manual headers formatting.
*   **Solution:** Refactored the completion step to use the native **OpenAI Node** (`n8n-nodes-base.openAi`) utilizing the `Complete` operation and enabling the `Simplify` toggle. This natively handles header assembly, token insertion, and returns a sanitized `message.content` property.

---

## 🚀 Setup & Installation

### Prerequisites
*   [Docker & Docker Compose](https://docs.docker.com/get-docker/) installed.
*   A Telegram Bot Token (obtained from [@BotFather](https://t.me/BotFather)).
*   An OpenAI API Key (obtained from the [OpenAI Platform](https://platform.openai.com/)).
*   [Ngrok](https://ngrok.com/) installed (for exposing the local port `5678` to the internet).

### Step-by-Step Deployment

1.  **Clone the Repository:**
    ```bash
    git clone https://github.com/your-username/fieldops-ai.git
    cd fieldops-ai
    ```

2.  **Configure Environment Variables:**
    Copy the template file to `.env` and fill in your keys:
    ```bash
    cp .env.example .env
    ```
    *Open the `.env` file and configure:*
    *   `POSTGRES_USER` and `POSTGRES_PASSWORD` (Database credentials)
    *   `N8N_ENCRYPTION_KEY` (Random secure string)
    *   `N8N_BASIC_AUTH_USER` and `N8N_BASIC_AUTH_PASSWORD` (Your n8n admin panel login)
    *   `OPENAI_API_KEY` (Your OpenAI Project API Key)

3.  **Start the Services:**
    Launch the container stack:
    ```bash
    docker compose up -d
    ```
    *This starts:*
    *   `postgres_db` (Postgres 15 database loaded with `init.sql` schemas).
    *   `n8n_app` (n8n node orchestrator mapped to `./n8n_data`).

4.  **Create Ngrok Tunnel:**
    In a new terminal window, start Ngrok to expose the n8n webhook port:
    ```bash
    ngrok http 5678
    ```
    Copy the forwarding HTTPS URL generated by Ngrok (e.g. `https://your-subdomain.ngrok-free.dev`).

5.  **Configure Webhook URL in Docker Compose:**
    *   Open `docker-compose.yml`.
    *   Locate the `WEBHOOK_URL` property under the `n8n` service configuration.
    *   Replace it with your Ngrok HTTPS URL.
    *   Apply the change by running:
        ```bash
        docker compose up -d --force-recreate n8n
        ```

6.  **Import the Workflow & Run:**
    *   Open n8n in your browser (`http://localhost:5678`) and log in.
    *   Go to **Workflows** -> **Import from file** and upload `flujo_telegram_ia.json`.
    *   Double-click the **Generar Reporte IA** (OpenAI) node and link your OpenAI credentials.
    *   Double-click the **Telegram Trigger** node and link your Telegram Bot API credentials.
    *   Toggle the workflow to **Active** (upper right corner).
    *   Go to Telegram and send `/start` to your bot to test the flow!
