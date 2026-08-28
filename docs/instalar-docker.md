# Instalar o Docker Desktop (Windows 10 Pro, sem admin nesta sessão)

O ambiente da Fase 0 depende inteiramente de Docker. Nesta máquina **não há
Docker, Podman nem WSL com distro instalada**, e a sessão do Claude Code roda
**sem privilégios de administrador** — então esta parte tem que ser feita por
você, uma única vez, numa janela elevada.

## Diagnóstico desta máquina (2026-08-28)

| Item | Estado |
|---|---|
| Windows | 10 Pro, build 19045 |
| RAM | 7,9 GB  → ver `docs/ajustes-ambiente-8gb.md` |
| Disco livre em C: | ~65 GB (ok) |
| Hypervisor presente | Sim |
| Docker / Podman | Ausentes |
| WSL | `wsl.exe` existe, **sem distro instalada** |
| Admin na sessão atual | Não |

## Passo a passo

### 1. Habilitar WSL2 (PowerShell **como Administrador**)

```powershell
wsl --install --no-distribution
```

Isso liga os recursos `Microsoft-Windows-Subsystem-Linux` e
`VirtualMachinePlatform`. **Reinicie o Windows** quando pedir.

Se `wsl --install` reclamar, faça manualmente (ainda como admin) e reinicie:

```powershell
dism.exe /online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart
dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart
```

Depois do reboot, atualize o kernel e fixe a v2:

```powershell
wsl --update
wsl --set-default-version 2
```

> Se a BIOS estiver com virtualização desligada (`VirtualizationFirmwareEnabled`
> apareceu `False` aqui, mas o hypervisor está presente — provável Hyper-V já
> ativo): se o `wsl` falhar com erro de virtualização, entre na BIOS/UEFI e
> ligue **Intel VT-x / AMD-V** e **SVM**.

### 2. Instalar o Docker Desktop

Opção A — winget (o winget desta máquina é de escopo usuário; talvez peça
elevação no meio):

```powershell
winget install -e --id Docker.DockerDesktop
```

Opção B — instalador manual: baixe em <https://www.docker.com/products/docker-desktop/>
e rode `Docker Desktop Installer.exe` **como administrador**, deixando marcado
"Use WSL 2 instead of Hyper-V".

### 3. Primeira execução

1. Abra o **Docker Desktop** pelo menu Iniciar.
2. Aceite os termos (a licença Docker Desktop é gratuita para uso pessoal /
   pequenas empresas / educação).
3. Settings → **General** → confirme "Use the WSL 2 based engine".
4. Settings → **Resources** → deixe pelo menos **4 CPUs** e o máximo de RAM
   que a máquina permitir (ver ajuste do `.wslconfig` em
   `docs/ajustes-ambiente-8gb.md`).

### 4. Validar (PowerShell normal, sem admin)

```powershell
docker --version
docker compose version
docker run --rm hello-world
```

Se os três funcionarem, me avise que eu retomo a Fase 0 daqui
(`docker compose up airflow-init` → `docker compose up -d` → restore do
AdventureWorks → carga do Olist → validações).

## O que já está pronto (não precisa refazer)

- `.env` gerado com senhas fortes reais (SA do SQL Server com o padrão de
  complexidade exigido) + `FERNET_KEY` do Airflow.
- `docker-compose.yaml` oficial do Airflow 3.3.1 baixado.
- Pastas `dags/ logs/ plugins/ config/` criadas.
- `sources/sqlserver_backup/AdventureWorks2022.bak` baixado (200 MB, formato
  de backup válido).

## O que ainda falta você fornecer

- **Token da API do Kaggle** para baixar o dataset Olist: em
  <https://www.kaggle.com/settings> → "Create New Token" → salve o
  `kaggle.json` em `%USERPROFILE%\.kaggle\kaggle.json` (ou me passe os valores
  `KAGGLE_USERNAME` / `KAGGLE_KEY` para eu configurar como variável de
  ambiente).
