# Фінальний проєкт: DevOps-інфраструктура на AWS

Terraform одним `apply` піднімає в `us-west-2` мережу, кластер EKS, базу RDS, реєстр ECR, Jenkins, Argo CD та моніторинг (Prometheus і Grafana). Django-застосунок збирає Jenkins, а в кластер його доставляє Argo CD.

## Архітектура

```mermaid
flowchart LR
  dev[git push] --> app[(app repo)]
  app --> jenkins[Jenkins + Kaniko]
  jenkins -->|образ| ecr[(ECR)]
  jenkins -->|новий тег| chart[(goit-django-chart)]
  chart --> argo[Argo CD]
  argo --> django[Django + HPA]
  ecr --> django
  django --> rds[(RDS PostgreSQL)]
  prom[Prometheus] --> django
  grafana[Grafana] --> prom
```

| Компонент | Де | Деталі |
|---|---|---|
| VPC | `modules/vpc` | 3 публічні та 3 приватні підмережі, Internet Gateway, NAT Gateway |
| EKS | `modules/eks` | Kubernetes 1.36, вузли в приватних підмережах, EBS CSI driver |
| ECR | `modules/ecr` | незмінні теги (`IMMUTABLE`), сканування при завантаженні |
| RDS / Aurora | `modules/rds` | приватна зашифрована база |
| Jenkins | `modules/jenkins` | Helm, pipeline job створюється через JCasC |
| Argo CD | `modules/argo_cd` | Helm, Application з auto-sync |
| Моніторинг | `modules/monitoring` | Prometheus, Grafana, два дашборди |
| Метрики для HPA | `modules/metrics_server` | metrics-server |
| Стейт | `modules/s3-backend` | S3 з версіонуванням і DynamoDB для блокування |

## Структура

```
Project/
├── main.tf, backend.tf, outputs.tf, variables.tf
├── modules/            # s3-backend, vpc, ecr, eks, rds, jenkins, argo_cd, metrics_server, monitoring
├── charts/django-app/  # Deployment, Service, ConfigMap, Secret, HPA
└── Django/
    ├── app/            # код застосунку
    ├── Dockerfile
    ├── Jenkinsfile
    └── docker-compose.yaml
```

Репозиторії: цей (гілка `final-project`, бо Git не дозволяє пробіл у назві) та [`goit-django-chart`](https://github.com/Stenvar21/goit-django-chart), з якого читає Argo CD. Чарт у `charts/django-app` тут є копією для перевірки; джерело правди для деплою це `goit-django-chart`.

## Запуск

Потрібні AWS CLI (виконаний вхід), Terraform 1.5+, kubectl, Helm.

Секрети передаються лише змінними середовища:

```bash
read -rs "TF_VAR_db_password?DB password: "; export TF_VAR_db_password        # zsh; 8+ символів, без пробілів і / @ "
read -rs "TF_VAR_github_token?GitHub token: "; export TF_VAR_github_token
```

GitHub fine-grained token: **Contents: Read and write** для `goit-django-chart`, читання `goit-my-microservice-project`.

| Змінна | За замовчуванням | Призначення |
|---|---|---|
| `db_password` | немає | пароль головного користувача бази |
| `github_token` | немає | доступ Jenkins та Argo CD до репозиторіїв |
| `use_aurora` | `false` | `true` створює Aurora замість RDS |

Перший запуск (бакет для стейту створює сам проєкт):

```bash
cd Project
mv backend.tf backend.tf.off && terraform init -reconfigure
terraform apply -target=module.s3_backend
mv backend.tf.off backend.tf && terraform init -migrate-state
terraform apply
aws eks update-kubeconfig --name final-project-eks --region us-west-2
```

Після чистого `apply` ECR порожній, тому поди Django у стані `ImagePullBackOff` до першої збірки в Jenkins.

## Доступ до сервісів

```bash
kubectl get all -n jenkins
kubectl get all -n argocd
kubectl get all -n monitoring
```

Кожен `port-forward` працює в окремому вікні термінала.

| Сервіс | Команда | Адреса | Пароль користувача `admin` |
|---|---|---|---|
| Jenkins | `kubectl port-forward svc/jenkins 8080:8080 -n jenkins` | http://localhost:8080 | `terraform output -raw jenkins_admin_password_command` |
| Argo CD | `kubectl port-forward svc/argocd-server 8081:443 -n argocd` | https://localhost:8081 | `terraform output -raw argo_cd_admin_password_command` |
| Grafana | `kubectl port-forward svc/grafana 3000:80 -n monitoring` | http://localhost:3000 | `terraform output -raw grafana_admin_password_command` |
| Prometheus | `kubectl port-forward svc/prometheus-server 9090:80 -n monitoring` | http://localhost:9090 | не потрібен |

`terraform output` виводить команду, яку треба виконати, щоб отримати пароль.

## CI/CD

1. У Jenkins запустити job `goit-django-docker` (**Build Now**).
2. Kaniko збирає образ із `Project/Django` і пушить у ECR з тегом `v1.0.<N>-<sha>`.
3. Jenkins записує новий тег у `values.yaml` репозиторію `goit-django-chart`.
4. Argo CD бачить коміт (опитує Git приблизно раз на 3 хвилини) і оновлює Deployment.

```bash
kubectl -n argocd get applications                                  # django-app: Synced / Healthy
kubectl exec deploy/django-app-django -- python manage.py migrate   # міграції в RDS
kubectl get svc django-app-django                                   # адреса застосунку, сторінка /admin/
```

## Моніторинг

Prometheus збирає метрики вузлів (node-exporter), контейнерів (cAdvisor) та об'єктів Kubernetes (kube-state-metrics), зберігає їх 3 дні на EBS-диску. У Grafana є два дашборди:

- **Django app and autoscaling**: CPU та пам'ять подів, кількість реплік HPA, перезапуски, навантаження вузлів;
- **Node Exporter Full** (grafana.com, ID 1860): детальні метрики вузлів.

У Prometheus сторінка **Status → Targets** показує, чи всі джерела метрик `UP`.

## Автомасштабування

HPA тримає від 2 до 6 подів Django при цілі 70% CPU. Перевірка під навантаженням:

```bash
kubectl run load --image=busybox:1.36 --restart=Never -- /bin/sh -c 'for i in 1 2 3 4 5 6 7 8; do while true; do wget -q -O /dev/null http://django-app-django/admin/login/; done & done; wait'
kubectl get hpa -w
kubectl delete pod load   # зупинити навантаження
```

Кількість вузлів фіксована на 2 (межі node group 2–3); Cluster Autoscaler не встановлено, тож масштабуються поди, а не вузли.

## Результати перевірки

Повний запуск в AWS 27.12.2026:

| Що перевірено | Результат |
|---|---|
| `terraform apply` | усі модулі розгорнуті |
| CI/CD | Jenkins зібрав `v1.0.2-f51d720` і записав тег у репозиторій чарта, Argo CD розгорнув його: `Synced / Healthy` |
| База | `manage.py migrate` застосував міграції в RDS |
| Автомасштабування | під навантаженням HPA збільшив кількість подів з 2 до 6 |
| Моніторинг | дашборди Grafana показують метрики подів, HPA та вузлів |
| Aurora | лише `validate` і `plan`, див. обмеження нижче |

### Jenkins
![Успішна збірка Jenkins](docs/jenkins.png)

### Argo CD
![django-app: Synced і Healthy](docs/argocd.png)

### HPA під навантаженням
![HPA: 6 реплік](docs/hpa.png)

### Grafana
![Дашборд застосунку](docs/grafana.png)
![Node Exporter Full](docs/grafana-nodes.png)

## Безпека

- Вузли EKS і база в приватних підмережах; база без публічного доступу.
- Security Group бази пускає лише порт бази й лише з CIDR VPC.
- Jenkins, Argo CD, Grafana та Prometheus мають тип `ClusterIP`: з інтернету вони недоступні, тільки через `port-forward`. Назовні відкритий лише сам застосунок.
- Jenkins пушить у ECR через IAM-роль ServiceAccount (IRSA) з правами лише на один репозиторій, без ключів доступу.
- Паролів і токенів у Git немає: `sensitive`-змінні Terraform і Kubernetes Secret. Значення зберігаються у стейті, тому бакет закритий для публічного доступу.
- Для продакшену: `manage_master_user_password = true`, щоб пароль бази жив у Secrets Manager і не потрапляв у стейт (тоді Django має читати його звідти, наприклад через External Secrets Operator); TLS для застосунку; `DJANGO_DEBUG=false` і gunicorn замість `runserver`.

## Модуль RDS / Aurora

`use_aurora = false` створює `aws_db_instance`, `true` створює Aurora-кластер із writer та readers. В обох режимах є Subnet Group, Security Group і Parameter Group (`max_connections`, `log_statement`, `work_mem`).

Звичайна RDS:

```hcl
module "rds" {
  source = "./modules/rds"

  name       = "final-project-db"
  use_aurora = false

  engine                     = "postgres"
  engine_version             = "17.12"
  parameter_group_family_rds = "postgres17"
  instance_class             = "db.t3.micro"

  db_name            = "myapp"
  username           = "dbadmin"
  password           = var.db_password
  vpc_id             = module.vpc.vpc_id
  subnet_private_ids = module.vpc.private_subnets
}
```

Aurora PostgreSQL:

```hcl
module "rds" {
  source = "./modules/rds"

  name       = "final-project-db"
  use_aurora = true

  engine_cluster                = "aurora-postgresql"
  engine_version_cluster        = "17.12"
  parameter_group_family_aurora = "aurora-postgresql17"
  aurora_replica_count          = 1
  instance_class                = "db.t3.medium"

  db_name            = "myapp"
  username           = "dbadmin"
  password           = var.db_password
  vpc_id             = module.vpc.vpc_id
  subnet_private_ids = module.vpc.private_subnets
}
```

У цьому проєкті достатньо `terraform apply -var use_aurora=true`. Зміна типу видаляє один набір ресурсів і створює інший, дані не переносяться.

| Змінна | Тип | За замовчуванням | Опис |
|---|---|---|---|
| `name` | `string` | обов'язкова | префікс назв бази та пов'язаних ресурсів |
| `use_aurora` | `bool` | `false` | Aurora замість звичайної RDS |
| `engine` | `string` | `"postgres"` | двигун RDS: postgres, mysql, mariadb |
| `engine_version` | `string` | `"17.12"` | версія двигуна RDS |
| `parameter_group_family_rds` | `string` | `"postgres17"` | сімейство parameter group для RDS |
| `engine_cluster` | `string` | `"aurora-postgresql"` | двигун Aurora |
| `engine_version_cluster` | `string` | `"17.12"` | версія Aurora |
| `parameter_group_family_aurora` | `string` | `"aurora-postgresql17"` | сімейство parameter group для Aurora |
| `aurora_replica_count` | `number` | `1` | кількість reader-інстансів Aurora |
| `instance_class` | `string` | `"db.t3.medium"` | клас інстансу |
| `allocated_storage` | `number` | `20` | диск RDS у GiB (Aurora росте сама) |
| `db_name` | `string` | `"appdb"` | назва бази |
| `username` | `string` | `"dbadmin"` | головний користувач |
| `password` | `string` | обов'язкова | пароль, від 8 символів (`sensitive`) |
| `vpc_id` | `string` | обов'язкова | ID VPC |
| `subnet_private_ids` | `list(string)` | обов'язкова | приватні підмережі, щонайменше у двох AZ |
| `subnet_public_ids` | `list(string)` | `[]` | публічні підмережі для `publicly_accessible = true` |
| `publicly_accessible` | `bool` | `false` | доступ з інтернету |
| `multi_az` | `bool` | `false` | standby в іншій AZ (лише RDS) |
| `allowed_cidr_blocks` | `list(string)` | `[]` | кому відкрити порт; порожньо означає CIDR VPC |
| `backup_retention_period` | `number` | `7` | скільки днів зберігати бекапи |
| `skip_final_snapshot` | `bool` | `true` | видаляти без фінального знімка (лише для навчання) |
| `deletion_protection` | `bool` | `false` | захист від видалення |
| `parameters` | `map(string)` | `max_connections`, `log_statement`, `work_mem` | параметри інстансу; для MySQL задати свої |
| `cluster_parameters` | `map(string)` | `{}` | параметри кластера Aurora |
| `tags` | `map(string)` | `{}` | теги ресурсів |

Виходи модуля: `endpoint`, `reader_endpoint`, `port`, `db_name`, `username`, `security_group_id`, `subnet_group_name`, `parameter_group_name`.

## Локальний запуск без AWS

```bash
cd Project/Django
cp .env.example .env      # задати власний пароль
docker compose up --build # http://localhost:8000/admin/
```

## Обмеження безкоштовного плану AWS

- RDS дозволяє лише класи `micro` і відхиляє 7 днів бекапів, тому в `main.tf` задано `db.t3.micro` та `backup_retention_period = 1`.
- Aurora на безкоштовному плані доступна лише в режимі express configuration, який тут не використовується, тому режим Aurora перевірений тільки `validate` та `plan`, не `apply`.

## Відхилення від структури в завданні

- У `modules/argo_cd` файл називається `argo_cd.tf`, а не `jenkins.tf` (у завданні це схоже на друкарську помилку).
- Додано модулі `monitoring` та `metrics_server`.

## Видалення

Спершу застосунки, щоб Kubernetes прибрав балансувальник і диски, потім інфраструктуру:

```bash
kubectl -n argocd delete application django-app   # Argo прибирає застосунок і його балансувальник
terraform destroy -target=module.argo_cd -target=module.monitoring -target=module.jenkins -target=module.metrics_server -target=kubernetes_secret_v1.django_db
aws elb describe-load-balancers --region us-west-2 --query 'LoadBalancerDescriptions[].LoadBalancerName'   # дочекатися []
terraform destroy -target=module.eks -target=module.ecr -target=module.vpc -target=module.rds
mv backend.tf backend.tf.off && terraform init -migrate-state -force-copy
terraform destroy -target=module.s3_backend && mv backend.tf.off backend.tf
aws ec2 describe-volumes --region us-west-2 --filters Name=status,Values=available --query 'Volumes[].VolumeId'   # має бути []
```
