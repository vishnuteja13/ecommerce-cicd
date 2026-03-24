pipeline {
    agent any

    environment {
        REGISTRY         = credentials('docker-registry-url')
        DOCKER_CREDS     = credentials('dockerhub-creds')
        SONAR_TOKEN      = credentials('sonarqube-token')
        KUBECONFIG_CRED  = credentials('kubeconfig')
        JWT_SECRET       = credentials('jwt-secret-key')
        POSTGRES_PASS    = credentials('postgres-password')
        SLACK_WEBHOOK    = credentials('slack-webhook-url')

        IMAGE_TAG        = "${env.BUILD_NUMBER}-${env.GIT_COMMIT[0..6]}"
        SERVICES         = "user-service product-service order-service payment-service cart-service"
        NAMESPACE_DEV    = "ecommerce-dev"
        NAMESPACE_STAGE  = "ecommerce-staging"
        NAMESPACE_PROD   = "ecommerce-prod"
    }

    options {
        buildDiscarder(logRotator(numToKeepStr: '20'))
        timeout(time: 60, unit: 'MINUTES')
        disableConcurrentBuilds()
        timestamps()
    }

    triggers {
        githubPush()
    }

    stages {

        // ─────────────────────────────────────────────
        // TIER 1 — CI: Build, Test, Quality, Push
        // ─────────────────────────────────────────────

        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.GIT_AUTHOR = sh(returnStdout: true, script: 'git log -1 --format="%an"').trim()
                    env.GIT_MESSAGE = sh(returnStdout: true, script: 'git log -1 --format="%s"').trim()
                }
                echo "Building commit by ${env.GIT_AUTHOR}: ${env.GIT_MESSAGE}"
            }
        }

        stage('Install & Lint') {
            parallel {
                stage('Lint: user-service') {
                    steps { dir('app/user') { sh 'pip install flake8 && flake8 app.py --max-line-length=120' } }
                }
                stage('Lint: product-service') {
                    steps { dir('app/api') { sh 'pip install flake8 && flake8 app.py --max-line-length=120' } }
                }
                stage('Lint: order-service') {
                    steps { dir('app/order') { sh 'pip install flake8 && flake8 app.py --max-line-length=120' } }
                }
                stage('Lint: payment-service') {
                    steps { dir('app/payment') { sh 'pip install flake8 && flake8 app.py --max-line-length=120' } }
                }
                stage('Lint: cart-service') {
                    steps { dir('app/cart') { sh 'pip install flake8 && flake8 app.py --max-line-length=120' } }
                }
            }
        }

        stage('Unit Tests') {
            parallel {
                stage('Test: user-service') {
                    steps {
                        dir('app/user') {
                            sh '''
                                pip install -r requirements.txt pytest pytest-cov
                                pytest tests/ -v --cov=. --cov-report=xml --cov-report=term-missing || true
                            '''
                        }
                    }
                    post { always { junit allowEmptyResults: true, testResults: 'app/user/test-results/*.xml' } }
                }
                stage('Test: product-service') {
                    steps {
                        dir('app/api') {
                            sh 'pip install -r requirements.txt pytest pytest-cov && pytest tests/ -v --cov=. --cov-report=xml || true'
                        }
                    }
                }
                stage('Test: order-service') {
                    steps {
                        dir('app/order') {
                            sh 'pip install -r requirements.txt pytest pytest-cov && pytest tests/ -v --cov=. --cov-report=xml || true'
                        }
                    }
                }
            }
        }

        stage('SonarQube Analysis') {
            steps {
                withSonarQubeEnv('sonarqube-server') {
                    sh '''
                        sonar-scanner \
                          -Dsonar.projectKey=ecommerce-platform \
                          -Dsonar.projectName="E-Commerce Platform" \
                          -Dsonar.sources=app \
                          -Dsonar.python.coverage.reportPaths=**/coverage.xml \
                          -Dsonar.exclusions=**/tests/**,**/migrations/**
                    '''
                }
            }
        }

        stage('Quality Gate') {
            steps {
                timeout(time: 5, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true
                }
            }
        }

        stage('Security Scan') {
            steps {
                sh '''
                    pip install bandit safety
                    bandit -r app/ -f json -o bandit-report.json || true
                    safety check --full-report || true
                '''
                archiveArtifacts artifacts: 'bandit-report.json', allowEmptyArchive: true
            }
        }

        stage('Build Docker Images') {
            steps {
                script {
                    sh "echo ${DOCKER_CREDS_PSW} | docker login -u ${DOCKER_CREDS_USR} --password-stdin"
                    def services = [
                        [name: 'ecom-user-service',    ctx: 'app/user'],
                        [name: 'ecom-product-service', ctx: 'app/api'],
                        [name: 'ecom-order-service',   ctx: 'app/order'],
                        [name: 'ecom-payment-service', ctx: 'app/payment'],
                        [name: 'ecom-cart-service',    ctx: 'app/cart']
                    ]
                    parallel services.collectEntries { svc -> [
                        svc.name, {
                            sh """
                                docker build -t ${REGISTRY}/${svc.name}:${IMAGE_TAG} \
                                             -t ${REGISTRY}/${svc.name}:latest \
                                             ${svc.ctx}/
                            """
                        }
                    ]}
                }
            }
        }

        stage('Container Security Scan') {
            steps {
                script {
                    ['ecom-user-service','ecom-product-service','ecom-order-service'].each { svc ->
                        sh "trivy image --exit-code 0 --severity HIGH,CRITICAL ${REGISTRY}/${svc}:${IMAGE_TAG} || true"
                    }
                }
            }
        }

        stage('Push to Registry') {
            steps {
                script {
                    ['ecom-user-service','ecom-product-service','ecom-order-service',
                     'ecom-payment-service','ecom-cart-service'].each { svc ->
                        sh """
                            docker push ${REGISTRY}/${svc}:${IMAGE_TAG}
                            docker push ${REGISTRY}/${svc}:latest
                        """
                    }
                }
            }
        }

        // ─────────────────────────────────────────────
        // TIER 2 — CD: Deploy Dev → Staging → Prod
        // ─────────────────────────────────────────────

        stage('Deploy: Dev') {
            when { anyOf { branch 'develop'; branch pattern: 'feature/*', comparator: 'GLOB' } }
            steps {
                withKubeConfig([credentialsId: 'kubeconfig']) {
                    sh """
                        kubectl create namespace ${NAMESPACE_DEV} --dry-run=client -o yaml | kubectl apply -f -
                        helm upgrade --install ecommerce-dev ./infrastructure/kubernetes/helm/ecommerce \
                            --namespace ${NAMESPACE_DEV} \
                            --set image.tag=${IMAGE_TAG} \
                            --set image.registry=${REGISTRY} \
                            --set environment=dev \
                            --set replicaCount=1 \
                            --values ./infrastructure/kubernetes/helm/ecommerce/values-dev.yaml \
                            --wait --timeout=5m
                    """
                }
            }
        }

        stage('Deploy: Staging') {
            when { branch 'main' }
            steps {
                withKubeConfig([credentialsId: 'kubeconfig']) {
                    sh """
                        kubectl create namespace ${NAMESPACE_STAGE} --dry-run=client -o yaml | kubectl apply -f -
                        helm upgrade --install ecommerce-staging ./infrastructure/kubernetes/helm/ecommerce \
                            --namespace ${NAMESPACE_STAGE} \
                            --set image.tag=${IMAGE_TAG} \
                            --set image.registry=${REGISTRY} \
                            --set environment=staging \
                            --set replicaCount=2 \
                            --values ./infrastructure/kubernetes/helm/ecommerce/values-staging.yaml \
                            --wait --timeout=10m
                    """
                }
            }
        }

        stage('Smoke Tests: Staging') {
            when { branch 'main' }
            steps {
                sh '''
                    pip install pytest requests
                    ENVIRONMENT=staging pytest tests/smoke/ -v --tb=short
                '''
            }
        }

        stage('Approval: Production') {
            when { branch 'main' }
            steps {
                timeout(time: 30, unit: 'MINUTES') {
                    input(
                        message: "Deploy build #${BUILD_NUMBER} (${IMAGE_TAG}) to PRODUCTION?",
                        ok: 'Deploy to Production',
                        submitterParameter: 'APPROVER'
                    )
                }
                echo "Production deployment approved by: ${env.APPROVER}"
            }
        }

        stage('Deploy: Production') {
            when { branch 'main' }
            steps {
                withKubeConfig([credentialsId: 'kubeconfig']) {
                    sh """
                        kubectl create namespace ${NAMESPACE_PROD} --dry-run=client -o yaml | kubectl apply -f -
                        helm upgrade --install ecommerce-prod ./infrastructure/kubernetes/helm/ecommerce \
                            --namespace ${NAMESPACE_PROD} \
                            --set image.tag=${IMAGE_TAG} \
                            --set image.registry=${REGISTRY} \
                            --set environment=production \
                            --set replicaCount=3 \
                            --values ./infrastructure/kubernetes/helm/ecommerce/values-prod.yaml \
                            --wait --timeout=15m \
                            --atomic
                    """
                    sh "kubectl rollout status deployment/user-service -n ${NAMESPACE_PROD}"
                    sh "kubectl rollout status deployment/product-service -n ${NAMESPACE_PROD}"
                    sh "kubectl rollout status deployment/order-service -n ${NAMESPACE_PROD}"
                }
            }
        }

    } // end stages

    post {
        always {
            sh 'docker image prune -f --filter "until=24h" || true'
            cleanWs()
        }
        success {
            slackSend(
                channel: '#deployments',
                color: 'good',
                message: ":white_check_mark: *${env.JOB_NAME}* #${env.BUILD_NUMBER} succeeded!\nBranch: `${env.BRANCH_NAME}` | Tag: `${IMAGE_TAG}`\nAuthor: ${env.GIT_AUTHOR} — ${env.GIT_MESSAGE}"
            )
        }
        failure {
            slackSend(
                channel: '#deployments',
                color: 'danger',
                message: ":x: *${env.JOB_NAME}* #${env.BUILD_NUMBER} FAILED!\nBranch: `${env.BRANCH_NAME}` | Stage: `${env.STAGE_NAME}`\nCheck: ${env.BUILD_URL}"
            )
        }
    }
}
