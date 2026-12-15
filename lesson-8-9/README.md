# Terraform + Kubernetes + Helm: EKS, ECR і Django (lesson-7)

Інфраструктура в AWS (регіон `us-west-2`), описана як код за допомогою Terraform, і Django-застосунок, розгорнутий у Kubernetes за допомогою Helm.

Що створюється:

1. **VPC** (мережа з ДЗ5) із підмережами, Internet Gateway і NAT Gateway.
2. **EKS**: кластер Kubernetes у цій самій VPC з групою вузлів.
3. **ECR**: репозиторій Docker-образів, куди завантажується образ Django.
4. **Helm-чарт** `charts/django-app`: Deployment, Service (LoadBalancer), HPA (2-6 подів при навантаженні > 70%), ConfigMap зі змінними середовища.
5. **S3 + DynamoDB**: віддалений стейт Terraform.

## Структура проєкту

```
lesson-7/
├── main.tf              # провайдер AWS і виклик модулів
├── backend.tf           # бекенд для стейтів (S3 + DynamoDB)
├── outputs.tf           # загальні вихідні дані
├── .gitignore
├── .terraform.lock.hcl  # зафіксовані версії провайдерів
├── modules/
│   ├── s3-backend/      # S3-бакет і таблиця DynamoDB
│   ├── vpc/             # VPC, підмережі, IGW, NAT Gateway, маршрути
│   ├── ecr/             # репозиторій ECR
│   └── eks/             # кластер EKS, IAM-ролі, група вузлів
├── charts/
│   └── django-app/
│       ├── Chart.yaml
│       ├── values.yaml
│       └── templates/
│           ├── deployment.yaml
│           ├── service.yaml
│           ├── configmap.yaml
│           ├── hpa.yaml
│           ├── db-deployment.yaml   # Postgres для застосунку (див. нижче)
│           └── db-service.yaml
└── README.md
```

## Вимоги

- Terraform 1.5 або новіший
- AWS CLI з налаштованим входом (`aws sts get-caller-identity` має працювати)
- `kubectl` (версія не далі ніж на одну мінорну від кластера) і `helm` 3 або 4
- Docker (збирання образу)

## Модулі Terraform

### s3-backend
S3-бакет для стейту (версіювання, закритий публічний доступ) і таблиця DynamoDB `terraform-locks` для блокування.
Змінні: `bucket_name`, `table_name`. Виходи: `s3_bucket_name`, `s3_bucket_url`, `dynamodb_table_name`.

### vpc
VPC `10.0.0.0/16`, 3 публічні й 3 приватні підмережі в `us-west-2a/b/c`, Internet Gateway, NAT Gateway з Elastic IP, дві таблиці маршрутів. Підмережі позначені тегами `kubernetes.io/role/elb` (публічні) і `kubernetes.io/role/internal-elb` (приватні), за якими Kubernetes обирає підмережі для балансувальників.
Змінні: `vpc_cidr_block`, `public_subnets`, `private_subnets`, `availability_zones`, `vpc_name`. Виходи: `vpc_id`, `public_subnets`, `private_subnets`, `internet_gateway_id`, `nat_gateway_id`.

### ecr
Репозиторій із скануванням образів при push, незмінними тегами (`IMMUTABLE`) і політикою доступу.
Змінні: `ecr_name`, `scan_on_push`. Виходи: `repository_url`, `repository_arn`.

### eks
Створює:
- IAM-роль і кластер EKS (`aws_eks_cluster`) у приватних підмережах VPC;
- IAM-роль вузлів із політиками `AmazonEKSWorkerNodePolicy`, `AmazonEKS_CNI_Policy` і `AmazonEC2ContainerRegistryReadOnly` (остання дозволяє вузлам завантажувати образи з ECR);
- керовану групу вузлів (`aws_eks_node_group`).

Змінні: `cluster_name`, `subnet_ids`, `kubernetes_version`, `node_instance_type` (за замовчуванням `t3.medium`), `node_desired_size`, `node_min_size`, `node_max_size`.
Виходи: `cluster_name`, `cluster_endpoint`, `cluster_arn`, `node_group_name`, `node_role_arn`.

У `main.tf` використано Kubernetes 1.36 і тип вузлів `m7i-flex.large`: акаунт на безкоштовному плані AWS дозволяє запускати лише певні типи інстансів (список перевіряється командою `aws ec2 describe-instance-types --filters Name=free-tier-eligible,Values=true`), а `t3.medium` до них не входить.

## Перший запуск Terraform

Бакет для стейту створюється самим цим проєктом, тому порядок такий:

```bash
cd lesson-7
mv backend.tf backend.tf.off                  # 1. тимчасово вимикаємо бекенд
terraform init
terraform apply -target=module.s3_backend     # 2. створюємо бакет і таблицю
mv backend.tf.off backend.tf                  # 3. повертаємо бекенд
terraform init -migrate-state                 # 4. переносимо стейт у S3 (відповідь yes)
terraform apply                               # 5. створюємо решту: VPC, ECR, EKS
```

Створення кластера займає 10-15 хвилин, вузлів ще кілька хвилин.

## Доступ до кластера

```bash
aws eks update-kubeconfig --region us-west-2 --name lesson-7-eks
kubectl get nodes        # мають бути вузли у статусі Ready
```

## Образ Django в ECR

Образ збирається з Dockerfile застосунку з теми 4 (гілка `lesson-4`, папка `django/`). Одна зміна в коді: у `config/settings.py` дозволені хости читаються зі змінної середовища, щоб застосунок відповідав на адресі балансувальника:

```python
ALLOWED_HOSTS = os.environ.get('DJANGO_ALLOWED_HOSTS', 'localhost,127.0.0.1').split(',')
```

Збірка й завантаження (замініть `<ACCOUNT_ID>`; адреса репозиторію є у виході `ecr_repository_url`):

```bash
aws ecr get-login-password --region us-west-2 | docker login --username AWS --password-stdin <ACCOUNT_ID>.dkr.ecr.us-west-2.amazonaws.com
docker build --platform linux/amd64 -t lesson-7-django:v1 .
docker tag lesson-7-django:v1 <ACCOUNT_ID>.dkr.ecr.us-west-2.amazonaws.com/lesson-7-ecr:v1
docker push <ACCOUNT_ID>.dkr.ecr.us-west-2.amazonaws.com/lesson-7-ecr:v1
aws ecr describe-images --repository-name lesson-7-ecr --region us-west-2
```

Примітки:
- `--platform linux/amd64` потрібен, якщо образ збирається на Mac з Apple Silicon (вузли EKS мають архітектуру amd64);
- теги в репозиторії незмінні (`IMMUTABLE`), тому кожен новий образ треба завантажувати з новим тегом (`v2`, `v3`, ...), а не перезаписувати `latest`.

## Helm-чарт `charts/django-app`

| Шаблон | Що створює |
|---|---|
| `configmap.yaml` | ConfigMap зі змінними середовища (перенесені з `.env` теми 4); шаблон перебирає все з `config` у `values.yaml` |
| `deployment.yaml` | Deployment із образом із ECR; усі змінні підключаються через `envFrom` із ConfigMap; є `resources`, перевірки готовності й живості та анотація `checksum/config` (перезапуск подів при зміні ConfigMap) |
| `service.yaml` | Service типу `LoadBalancer` (порт 80 -> 8000) |
| `hpa.yaml` | HorizontalPodAutoscaler: від 2 до 6 подів при середньому CPU > 70% |
| `db-deployment.yaml`, `db-service.yaml` | Postgres 18 і Service `db` (див. нижче) |

Основні параметри `values.yaml`:

| Параметр | Значення | Опис |
|---|---|---|
| `image.repository`, `image.tag` | URL ECR, `v1` | образ застосунку |
| `service.type`, `service.port`, `service.targetPort` | `LoadBalancer`, 80, 8000 | зовнішній доступ |
| `resources` | requests 100m / 128Mi | HPA рахує 70% саме від `requests.cpu` |
| `autoscaling.*` | enabled, 2-6, 70 | параметри HPA |
| `config.*` | `POSTGRES_*`, `DJANGO_ALLOWED_HOSTS` | вміст ConfigMap |
| `db.enabled`, `db.image`, `db.resources` | true, `postgres:18` | вбудований Postgres |

### Встановлення

Автоскейлеру потрібен `metrics-server` (в EKS його за замовчуванням немає):

```bash
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm repo update
helm install metrics-server metrics-server/metrics-server -n kube-system

helm lint charts/django-app
helm install my-django charts/django-app
```

Оновлення після змін: `helm upgrade my-django charts/django-app`.

### Перевірка

```bash
kubectl get pods                 # 2 поди Django і 1 под бази, усі 1/1 Running
kubectl get svc my-django-django # EXTERNAL-IP: адреса балансувальника
curl -I http://<EXTERNAL-IP>/    # HTTP 200
kubectl get hpa                  # TARGETS показує поточне навантаження, наприклад cpu: 5%/70%
```

### Перевірка автомасштабування

Створено тимчасовий под, який безперервно надсилає запити до сервісу:

```bash
kubectl run load-test --image=busybox:1.36 --restart=Never -- /bin/sh -c 'for i in 1 2 3 4 5 6; do (while true; do wget -q -O /dev/null http://my-django-django; done) & done; wait'
kubectl get hpa -w
kubectl delete pod load-test
```

Результат: навантаження виросло з 5% до 422% від запиту CPU, і HPA збільшив кількість подів з 2 до 3, а потім до 6 (максимум).

## Відомі спрощення

- **Postgres у кластері.** Django під час старту підключається до бази, а хост `db` з теми 4 у Kubernetes не існує, тому в чарт додано простий Postgres (`db-deployment.yaml`, `db-service.yaml`). Дані зберігаються в `emptyDir` і зникнуть при перезапуску пода бази (постійний диск потребував би драйвера EBS CSI). Вимкнути вбудовану базу можна параметром `db.enabled: false` (наприклад, якщо використовується зовнішня БД).
- Пароль бази лежить у `values.yaml` / ConfigMap, як того вимагає завдання. У справжньому проєкті для цього використовують Secret. У репозиторії тільки значення-заглушка.
- `DJANGO_ALLOWED_HOSTS: "*"` і dev-сервер `runserver` прийнятні для навчання, але не для production.
- `force_destroy` у бакеті стейту і `force_delete` в ECR зручні для навчального проєкту, у робочому середовищі їх краще не вмикати.
- Параметр `dynamodb_table` у бекенді позначений як застарілий (сучасна альтернатива: `use_lockfile`). Таблицю залишено, бо вона входить до вимог завдання.

## Вартість і видалення ресурсів

EKS, вузли й NAT Gateway платні, тому після перевірки все видаляємо. Порядок важливий: балансувальник, створений Kubernetes, треба видалити до мережі, а стейт перед повним видаленням повернути в локальний бекенд (бакет зі стейтом теж видаляється):

```bash
helm uninstall my-django                  # видаляє LoadBalancer
helm uninstall metrics-server -n kube-system
# зачекати 1-2 хвилини, щоб балансувальник у AWS зник
terraform destroy -target=module.eks -target=module.ecr -target=module.vpc

mv backend.tf backend.tf.off              # повертаємо стейт у локальний файл
terraform init -migrate-state             # відповідь yes
terraform destroy                         # видаляє бакет і таблицю DynamoDB
mv backend.tf.off backend.tf              # відновлюємо файл для наступного запуску
```

Перед `git add` завжди перевіряйте `git status`: `.terraform/` і `*.tfstate*` у Git потрапляти не повинні.
