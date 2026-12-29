pipeline {
    agent any

    options {
        skipDefaultCheckout(true)
        disableConcurrentBuilds()
        timeout(time: 60, unit: 'MINUTES')
        timestamps()
    }

    environment {
        IMAGE_NAME = 'wosyh18/mirizoom-frontend'
        REPOSITORY_URL = 'https://github.com/MiriZoom-Refactoring/frontend.git'
        VITE_API_BASE_URL = '/api'
        BUILDX_CONFIG = "${JENKINS_HOME}/.buildx"
        BUILDER_NAME = 'mirizoom'
    }

    parameters {
        booleanParam(
            name: 'DEPLOY_EC2',
            defaultValue: false,
            description: '기존 EC2(Docker Compose)에도 배포'
        )
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script {
                    // Jenkins를 새로 만들어 빌드 번호가 1로 돌아가도 기존 태그를 덮어쓰지 않습니다.
                    env.IMAGE_TAG = "${env.BUILD_NUMBER}-${sh(script: 'git rev-parse --short=7 HEAD', returnStdout: true).trim()}"
                }
            }
        }

        stage('Validate') {
            steps {
                sh '''
                    set -eu

                    docker --version
                    test -f Dockerfile
                    test -f nginx.conf
                    test -f package.json
                    test -f package-lock.json

                    echo "Repository: ${REPOSITORY_URL}"
                    echo "Commit: $(git rev-parse HEAD)"
                    echo "Image: ${IMAGE_NAME}:${IMAGE_TAG}"
                    echo "API base URL: ${VITE_API_BASE_URL}"
                '''
            }
        }

        // 현재 package.json의 npm test는 실제 테스트가 아닙니다.
        // Vitest 설정 후 Docker 이미지 빌드 전에 Test stage를 추가해야 합니다.
        stage('Prepare Builder') {
            steps {
                sh '''
                    set -eu

                    # EC2(x86)에서 arm64 이미지를 빌드하기 위한 에뮬레이터. 재부팅하면 사라져 매번 등록합니다.
                    docker run --privileged --rm tonistiigi/binfmt --install arm64

                    docker buildx inspect "${BUILDER_NAME}" >/dev/null 2>&1 ||
                        docker buildx create --name "${BUILDER_NAME}" --driver docker-container
                    docker buildx inspect --bootstrap "${BUILDER_NAME}"
                '''
            }
        }

        stage('Build and Push Multi-Arch Image') {
            steps {
                withCredentials([
                    usernamePassword(
                        credentialsId: 'dockerhub-credentials',
                        usernameVariable: 'DOCKERHUB_USERNAME',
                        passwordVariable: 'DOCKERHUB_TOKEN'
                    ),
                    string(
                        credentialsId: 'mirizoom-kakao-js-key',
                        variable: 'VITE_KAKAO_JS_KEY'
                    )
                ]) {
                    sh '''
                        set -eu

                        if [ -z "${VITE_KAKAO_JS_KEY}" ]
                        then
                            echo "mirizoom-kakao-js-key Credential 값이 비어 있습니다."
                            exit 1
                        fi

                        # 빌드 컨텍스트 밖에 두어 로그인 정보가 이미지에 들어가지 않게 합니다.
                        export DOCKER_CONFIG="$(mktemp -d)"
                        trap 'rm -rf "${DOCKER_CONFIG}"' EXIT

                        echo "${DOCKERHUB_TOKEN}" |
                            docker login \
                                --username "${DOCKERHUB_USERNAME}" \
                                --password-stdin

                        docker buildx build \
                            --builder "${BUILDER_NAME}" \
                            --platform linux/amd64,linux/arm64 \
                            --pull \
                            --build-arg VITE_API_BASE_URL="${VITE_API_BASE_URL}" \
                            --build-arg VITE_KAKAO_JS_KEY="${VITE_KAKAO_JS_KEY}" \
                            --tag "${IMAGE_NAME}:${IMAGE_TAG}" \
                            --tag "${IMAGE_NAME}:latest" \
                            --push \
                            .
                    '''
                }
            }
        }

        stage('Trigger EC2 Deploy') {
            when {
                expression { params.DEPLOY_EC2 }
            }
            steps {
                build(
                    job: 'mirizoom-deploy',
                    wait: false,
                    propagate: false,
                    parameters: [
                        string(name: 'SERVICE', value: 'frontend'),
                        string(name: 'IMAGE_TAG', value: "${IMAGE_TAG}")
                    ]
                )
            }
        }
    }

    post {
        success {
            echo "Frontend 이미지 Push 완료: ${IMAGE_NAME}:${IMAGE_TAG}"
        }

        failure {
            echo 'Frontend CI/CD 파이프라인 실행 중 실패했습니다.'
        }

        always {
            sh '''
                docker buildx prune --builder "${BUILDER_NAME}" --force --keep-storage 4GB >/dev/null 2>&1 || true
            '''

            deleteDir()
        }
    }
}
