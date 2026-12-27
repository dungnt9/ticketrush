// TicketRush CI pipeline: lint -> secret scan -> IaC scan -> build -> image scan -> integration test -> push
// Agent requirements: Docker + docker compose plugin, curl, bash.
// Credentials (Jenkins > Manage Credentials), never hardcoded:
//   - 'registry-creds'  : Username/Password for the image registry (Docker Hub for now, ECR later)
pipeline {
    agent { label 'docker' }

    options {
        timestamps()
        timeout(time: 30, unit: 'MINUTES')
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }

    parameters {
        booleanParam(name: 'PUSH_IMAGES', defaultValue: false, description: 'Push images to registry (main branch only)')
    }

    environment {
        REGISTRY_NAMESPACE = 'dungnt9'                       // change to your Docker Hub user
        IMAGE_TAG = "${env.GIT_COMMIT?.take(7) ?: env.BUILD_NUMBER}"   // immutable tag = commit SHA
        COMPOSE_PROJECT_NAME = "ticketrush-ci-${env.BUILD_NUMBER}"     // isolate parallel builds
    }

    stages {
        stage('Prepare') {
            steps {
                // docker compose refuses to even parse the file without POSTGRES_PASSWORD,
                // so the throwaway CI password must exist before the build stage.
                // set +x: Jenkins runs sh with -x, which would print the password into the build log
                // (it did in build #5: a throwaway value, but secrets never belong in logs).
                sh '''
                  set +x
                  umask 077
                  echo "POSTGRES_PASSWORD=$(openssl rand -hex 16)" > .env
                '''
            }
        }

        stage('Lint Helm chart') {
            steps {
                // helm runs in a container: nothing to install on the agent
                sh 'docker run --rm -v "$PWD":/work -w /work alpine/helm:3.16.3 lint deploy/helm/ticketrush'
            }
        }

        stage('Secret scan (gitleaks)') {
            steps {
                // Scans the whole Git history: a secret deleted in a later commit is still leaked.
                sh 'docker run --rm -v "$PWD":/repo zricethezav/gitleaks:v8.30.1 git /repo --redact --exit-code 1'
            }
        }

        stage('IaC scan (Trivy config)') {
            steps {
                // Terraform + Helm misconfigurations. Accepted risks live in .trivyignore with a reason.
                sh '''
                  for dir in infra deploy/helm/ticketrush; do
                    docker run --rm -v "$PWD":/repo -v trivy-cache:/root/.cache aquasec/trivy:0.77.0 config \
                      --exit-code 1 --severity HIGH,CRITICAL \
                      --ignorefile /repo/.trivyignore --skip-dirs '**/.terraform' /repo/$dir
                  done
                '''
            }
        }

        stage('Unit tests') {
            steps {
                // HTTP behaviour (200/409/400, liveness vs readiness) in memory, no database.
                // The real atomic UPDATE is exercised later by the integration test.
                sh '''
                  docker run --rm -v "$PWD/app":/src -w /src mcr.microsoft.com/dotnet/sdk:10.0-alpine \
                    dotnet test --project booking-api.Tests
                '''
            }
        }

        stage('Build images') {
            // Package mirrors (Alpine CDN, NuGet, npm) fail now and then: build #2 died on a
            // transient APKINDEX I/O error. One retry is cheaper than a red build to investigate.
            options { retry(2) }
            steps {
                sh 'docker compose build'
            }
        }

        stage('Security scan (Trivy)') {
            steps {
                // Fail on fixable HIGH/CRITICAL CVEs. Runs Trivy as a container: nothing to install on the agent.
                // trivy-cache keeps the 150 MB vulnerability DB between runs: without it every scan
                // re-downloaded it and build #3 hit Trivy's 5 min default timeout. Secrets: gitleaks stage.
                sh '''
                  for img in booking-api frontend; do
                    docker run --rm -v /var/run/docker.sock:/var/run/docker.sock -v trivy-cache:/root/.cache \
                      aquasec/trivy:0.77.0 image --exit-code 1 --ignore-unfixed --scanners vuln --timeout 15m \
                      --severity HIGH,CRITICAL ticketrush/$img:$IMAGE_TAG
                  done
                '''
            }
        }

        stage('Integration test') {
            steps {
                sh '''
                  docker compose up -d --wait
                  # PUBLISH_HOST: where published ports appear (docker = the dind daemon in infra/jenkins).
                  bash scripts/smoke-test.sh http://${PUBLISH_HOST:-localhost}:${FRONTEND_PORT:-8088}
                '''
            }
        }

        stage('Push images') {
            when { allOf { branch 'main'; expression { params.PUSH_IMAGES } } }
            steps {
                withCredentials([usernamePassword(credentialsId: 'registry-creds',
                                                  usernameVariable: 'REG_USER', passwordVariable: 'REG_PASS')]) {
                    sh '''
                      echo "$REG_PASS" | docker login -u "$REG_USER" --password-stdin
                      for img in booking-api frontend; do
                        docker tag ticketrush/$img:$IMAGE_TAG $REGISTRY_NAMESPACE/ticketrush-$img:$IMAGE_TAG
                        docker push $REGISTRY_NAMESPACE/ticketrush-$img:$IMAGE_TAG
                      done
                    '''
                }
            }
        }
    }

    post {
        always {
            sh 'docker compose logs --no-color > compose.log || true'
            archiveArtifacts artifacts: 'compose.log', allowEmptyArchive: true
            sh 'docker compose down -v || true; rm -f .env'
        }
    }
}
