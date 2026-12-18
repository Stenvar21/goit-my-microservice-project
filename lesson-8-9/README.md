# CI/CD на EKS: Jenkins + Argo CD + Helm + Terraform (lesson-8-9)

Повний ланцюжок CI/CD в AWS (регіон `us-west-2`), описаний як код:

- **CI (Jenkins):** pipeline збирає Docker-образ Django за допомогою Kaniko, завантажує його в ECR і оновлює тег образу у `values.yaml` Helm-чарту в окремому репозиторії.
- **CD (Argo CD):** сам спостерігає за репозиторієм чарту і розгортає зміни в кластер (GitOps).

Весь стенд піднімається однією командою `terraform apply`. Jenkins, Argo CD і його `Application` встановлюються через Helm-провайдер Terraform.

## Схема CI/CD

```mermaid
flowchart LR
    dev[Розробник] -->|push коду| repo1[(goit-my-microservice-project<br/>гілка lesson-8-9)]
    repo1 -->|Build Now| jenkins[Jenkins<br/>агент: Kaniko + git]
    jenkins -->|build + push<br/>образ v1.0.N| ecr[(AWS ECR)]
    jenkins -->|commit: tag v1.0.N<br/>push у main| repo2[(goit-django-chart<br/>charts/django-app)]
    argo[Argo CD<br/>в кластері] -->|pull, ~кожні 2-3 хв| repo2
    argo -->|sync: Deployment, Service, HPA...| k8s[Kubernetes EKS<br/>django-app]
    k8s -->|pull образу| ecr
```

Два репозиторії:

| Репозиторій | Що в ньому |
|---|---|
| `Stenvar21/goit-my-microservice-project` (гілка `lesson-8-9`) | Terraform, `Jenkinsfile`, код Django. Для Jenkins це джерело pipeline |
| `Stenvar21/goit-django-chart` (гілка `main`) | Helm-чарт `charts/django-app`. Jenkins пише в нього тег образу, Argo CD читає з нього |

Послідовність: Jenkins збирає образ `lesson-8-9-ecr:v1.0.<номер збірки>`, пушить його в ECR, змінює рядок `tag:` у `values.yaml` чарту і пушить коміт у `main`. Argo CD помічає новий коміт і оновлює Deployment у кластері (rolling update). У кластер Jenkins нічого не розгортає.

## Структура проєкту

```
lesson-8-9/
├── main.tf              # провайдери і виклик модулів
├── backend.tf           # бекенд стейту (S3 + DynamoDB)
├── variables.tf         # змінна github_token (sensitive)
├── outputs.tf           # виходи, зокрема команди для Jenkins і Argo CD
├── Jenkinsfile          # pipeline: Kaniko -> ECR -> оновлення тегу в чарті
├── django/              # код застосунку і Dockerfile
├── charts/django-app/   # Helm-чарт (копія того, що лежить у goit-django-chart)
├── docs/                # скріншоти для README
└── modules/
    ├── s3-backend/      # S3 + DynamoDB для стейту
    ├── vpc/             # VPC, підмережі, NAT
    ├── ecr/             # репозиторій образів (IMMUTABLE теги)
    ├── eks/             # кластер, вузли, OIDC, EBS CSI драйвер
    ├── jenkins/         # Jenkins через Helm + IAM-роль для Kaniko
    └── argo_cd/         # Argo CD через Helm + Application (чарт charts/)
        └── charts/      # helm-чарт з Application і репозиторієм
```

## Вимоги

- Terraform 1.5+, AWS CLI з робочим входом (`aws sts get-caller-identity`), `kubectl`, `helm`
- GitHub fine-grained token (див. нижче)

### GitHub-токен

Jenkins пушить у `goit-django-chart`, а Argo CD читає з нього, тому потрібен токен. Права: `Contents: Read and write` на `goit-django-chart` (запис тегу) і доступ на читання до `goit-my-microservice-project` (Jenkins клонує з нього `Jenkinsfile`, якщо репозиторій приватний).

Токен передається лише через змінну середовища і ніде не записується у файли:

```bash
read -rs TF_VAR_github_token; export TF_VAR_github_token
```

Команди `terraform` потрібно виконувати в цьому ж вікні терміналу.

## Як застосувати Terraform

Бакет для стейту створюється самим проєктом, тому перший запуск іде в такому порядку:

```bash
cd lesson-8-9
mv backend.tf backend.tf.off                  # 1. тимчасово вимикаємо бекенд
terraform init
terraform apply -target=module.s3_backend     # 2. створюємо бакет і таблицю
mv backend.tf.off backend.tf                  # 3. повертаємо бекенд
terraform init -migrate-state                 # 4. переносимо стейт у S3 (yes)
terraform plan                                # 5. перевірка (очікується 43 ресурси)
terraform apply                               # 6. все решта
```

`terraform apply` займає близько 11 хвилин. Він створює VPC, ECR, EKS з вузлами, EBS CSI драйвер (потрібен для диска Jenkins), Jenkins, Argo CD і `Application` `django-app`.

Підключення до кластера:

```bash
aws eks update-kubeconfig --region us-west-2 --name lesson-8-9-eks
kubectl get nodes
```

### metrics-server

Без `metrics-server` HPA застосунку не бачить CPU (`<unknown>/70%`), і Argo CD показує застосунок як `Degraded`. У EKS його немає за замовчуванням, тому він ставиться окремо:

```bash
helm upgrade --install metrics-server metrics-server \
  --repo https://kubernetes-sigs.github.io/metrics-server/ -n kube-system
```

## Як перевірити Jenkins job

1. Отримати адресу й пароль (команди також є у виходах Terraform):

   ```bash
   kubectl -n jenkins get svc jenkins -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'; echo
   kubectl -n jenkins get secret jenkins -o jsonpath='{.data.jenkins-admin-password}' | base64 -d; echo
   ```

2. Відкрити адресу в браузері за `http://`, логін `admin`.
3. Job `goit-django-docker` створюється автоматично (JCasC + Job DSL), seed-job не потрібен. Натиснути **Build Now**.
4. У консолі збірки (**Console Output**) видно: запуск агента-поду, збірку образу Kaniko, push у ECR і коміт тегу в чарт. Успіх: `Finished: SUCCESS`.
5. Перевірка результатів:

   ```bash
   aws ecr describe-images --repository-name lesson-8-9-ecr --region us-west-2 --query 'imageDetails[].imageTags'
   git ls-remote https://github.com/Stenvar21/goit-django-chart.git refs/heads/main
   ```

   У ECR з'являється тег `v1.0.<N>`, а в чарті коміт `Update image tag to v1.0.<N>`.

   Успішні збірки в Jenkins (перша і друга, з тегами `v1.0.1` і `v1.0.2`):

   ![Jenkins](docs/jenkins-builds.png)

## Як побачити результат в Argo CD

1. Отримати адресу, пароль і адресу застосунку:

   ```bash
   kubectl -n argocd get svc -l app.kubernetes.io/name=argocd-server -o jsonpath='{.items[0].status.loadBalancer.ingress[0].hostname}'; echo
   kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
   kubectl get svc django-app-django -n default -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'; echo
   ```

2. Argo CD відкривається за `https://` (сертифікат самопідписаний, браузер попередить), логін `admin`.
3. Application `django-app` має статуси **Synced** і **Healthy**:

   ![Argo CD](docs/argocd-django-app.png)

4. Застосунок за адресою з третьої команди (`http://`) відповідає стартовою сторінкою Django:

   ![Django](docs/django-app.png)

5. Перевірка повного циклу: після нової збірки в Jenkins (`v1.0.N+1`) Argo CD сам оновлює образ у Deployment, без ручних дій:

   ```bash
   kubectl get deploy django-app-django -n default -o jsonpath='{.spec.template.spec.containers[0].image}'; echo
   kubectl get pods -n default
   ```

   Argo CD опитує Git приблизно кожні 2-3 хвилини, тому оновлення з'являється з невеликою затримкою. Відкат робиться через `git revert` у репозиторії чарту: при автоматичній синхронізації відкат з інтерфейсу Argo CD вимкнений.

## Як це працює

- **EBS CSI драйвер** (`modules/eks`): диск Jenkins (10Gi, StorageClass `ebs-sc`) створюється як EBS-том. Драйверу потрібні OIDC-провайдер кластера та IAM-роль (IRSA).
- **IRSA для агентів Jenkins** (`modules/jenkins`): ServiceAccount `jenkins-sa` має IAM-роль із правом пушити лише в репозиторій `lesson-8-9-ecr`. Ключі AWS ніде не зберігаються.
- **Kaniko** збирає образ без Docker-демона у Pod-агенті. Агент має контейнери `kaniko` і `git`.
- **JCasC** (`modules/jenkins/values.yaml`): облікові дані GitHub та job `goit-django-docker` описані в конфігурації Jenkins і створюються при встановленні.
- **Argo CD** (`modules/argo_cd`): перший `helm_release` ставить Argo CD, другий (`argo_apps`, залежить від першого) створює Secret із репозиторієм і `Application` з автосинхронізацією (`prune` + `selfHeal`).
- **Secret для пароля БД** (чарт): пароль Postgres лежить у Secret, а не в ConfigMap. У репозиторії тільки значення-заглушка `change_me`.

## Відмінності від лекції

- Версії чартів оновлено: Jenkins 5.15.11, Argo CD 10.20.12 (у лекції 5.46.4, застаріла). Параметри диска Jenkins у `values.yaml` відповідають актуальному чарту (`persistence`, а не `controller.persistentVolume`).
- Образ Kaniko: офіційний репозиторій Google заархівовано, тому використано підтримуваний форк `registry.gitlab.com/gitlab-ci-utils/container-images/kaniko:debug`.
- Теги в ECR незмінні (`IMMUTABLE`), тож тег формується з номера збірки: `v1.0.${BUILD_NUMBER}`.
- Два окремі `helm_release` для Argo CD (сам Argo CD і застосунки) з `depends_on`, щоб CRD `Application` вже існували.
- `data "aws_eks_cluster"` має `depends_on = [module.eks]`, інакше Terraform читає кластер ще до його створення.
- Параметр `dynamodb_table` у бекенді позначений як застарілий (альтернатива: `use_lockfile`). Залишено, бо таблиця входила у вимоги ДЗ5.

## Вартість і видалення ресурсів

EKS, вузли, NAT і балансувальники платні, тому після перевірки все видаляємо. Спочатку видаляємо ресурси Kubernetes, які створюють балансувальники в AWS, інакше VPC не видалиться:

```bash
kubectl -n argocd delete application django-app     # видаляє застосунок і його LoadBalancer
helm uninstall metrics-server -n kube-system
# зачекати 1-2 хвилини і переконатися, що балансувальників більше немає:
aws elb describe-load-balancers --region us-west-2 --query 'LoadBalancerDescriptions[].DNSName'

terraform destroy -target=module.jenkins -target=module.argo_cd
terraform destroy -target=module.eks -target=module.ecr -target=module.vpc

mv backend.tf backend.tf.off                        # стейт назад у локальний файл
terraform init -migrate-state                       # yes
terraform destroy                                   # бакет і таблиця DynamoDB
mv backend.tf.off backend.tf
```
