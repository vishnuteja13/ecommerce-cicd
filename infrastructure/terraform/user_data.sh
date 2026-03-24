#!/bin/bash
set -euo pipefail
exec > >(tee /var/log/user-data.log) 2>&1

echo "=== Starting ${project_name} server bootstrap ==="

# ─── System Update ─────────────────────────────────────────────────────────
apt-get update -y
apt-get upgrade -y
apt-get install -y \
  apt-transport-https ca-certificates curl gnupg lsb-release \
  git wget unzip jq software-properties-common \
  htop vim net-tools

# ─── Docker ────────────────────────────────────────────────────────────────
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg
echo "deb [arch=amd64 signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/ubuntu $(lsb_release -cs) stable" > /etc/apt/sources.list.d/docker.list
apt-get update -y
apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

systemctl enable docker
systemctl start docker

# Add ubuntu user to docker group
usermod -aG docker ubuntu

# Docker Compose (standalone)
curl -SL "https://github.com/docker/compose/releases/download/v2.26.1/docker-compose-linux-x86_64" -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose

# ─── Java (for Jenkins agent) ──────────────────────────────────────────────
apt-get install -y openjdk-17-jdk
echo "JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64" >> /etc/environment

# ─── Jenkins ───────────────────────────────────────────────────────────────
curl -fsSL https://pkg.jenkins.io/debian-stable/jenkins.io-2023.key | gpg --dearmor -o /usr/share/keyrings/jenkins-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/jenkins-keyring.gpg] https://pkg.jenkins.io/debian-stable binary/" > /etc/apt/sources.list.d/jenkins.list
apt-get update -y
apt-get install -y jenkins

# Add jenkins to docker group
usermod -aG docker jenkins

# Set initial admin password
echo "${jenkins_admin_pass}" > /var/lib/jenkins/secrets/initialAdminPassword
chown jenkins:jenkins /var/lib/jenkins/secrets/initialAdminPassword

systemctl enable jenkins
systemctl start jenkins

# ─── kubectl ───────────────────────────────────────────────────────────────
curl -LO "https://dl.k8s.io/release/v1.29.3/bin/linux/amd64/kubectl"
install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
rm kubectl

# ─── Helm ──────────────────────────────────────────────────────────────────
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# ─── k3s (Kubernetes on single node) ──────────────────────────────────────
curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="v1.29.3+k3s1" sh -s - \
  --write-kubeconfig-mode 644 \
  --disable traefik \
  --node-name "ecommerce-master"

# Allow ubuntu and jenkins to use kubectl
mkdir -p /home/ubuntu/.kube
cp /etc/rancher/k3s/k3s.yaml /home/ubuntu/.kube/config
chown ubuntu:ubuntu /home/ubuntu/.kube/config
chmod 600 /home/ubuntu/.kube/config

mkdir -p /var/lib/jenkins/.kube
cp /etc/rancher/k3s/k3s.yaml /var/lib/jenkins/.kube/config
chown jenkins:jenkins /var/lib/jenkins/.kube/config
chmod 600 /var/lib/jenkins/.kube/config

# ─── Nginx Ingress Controller ──────────────────────────────────────────────
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.10.0/deploy/static/provider/cloud/deploy.yaml

# ─── Trivy (container security scanner) ────────────────────────────────────
apt-get install -y apt-transport-https gnupg
wget -qO - https://aquasecurity.github.io/trivy-repo/deb/public.key | gpg --dearmor | tee /usr/share/keyrings/trivy.gpg > /dev/null
echo "deb [signed-by=/usr/share/keyrings/trivy.gpg] https://aquasecurity.github.io/trivy-repo/deb generic main" | tee /etc/apt/sources.list.d/trivy.list
apt-get update && apt-get install -y trivy

# ─── SonarQube Scanner ─────────────────────────────────────────────────────
wget -q https://binaries.sonarsource.com/Distribution/sonar-scanner-cli/sonar-scanner-cli-5.0.1.3006-linux.zip -O /tmp/sonar-scanner.zip
unzip /tmp/sonar-scanner.zip -d /opt/
ln -sf /opt/sonar-scanner-5.0.1.3006-linux/bin/sonar-scanner /usr/local/bin/sonar-scanner
rm /tmp/sonar-scanner.zip

# ─── AWS CLI v2 ────────────────────────────────────────────────────────────
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip
unzip /tmp/awscliv2.zip -d /tmp
/tmp/aws/install
rm -rf /tmp/aws /tmp/awscliv2.zip

# ─── Python & tools ────────────────────────────────────────────────────────
apt-get install -y python3-pip python3-venv python3-dev
pip3 install pytest flake8 bandit safety requests

# ─── Data Volume Setup ─────────────────────────────────────────────────────
# Wait for EBS volume to attach
sleep 30
if lsblk /dev/xvdf > /dev/null 2>&1; then
  mkfs.ext4 /dev/xvdf || true
  mkdir -p /data
  echo "/dev/xvdf /data ext4 defaults,nofail 0 2" >> /etc/fstab
  mount -a
  chown ubuntu:ubuntu /data
fi

# ─── Kernel tuning for K8s ─────────────────────────────────────────────────
cat >> /etc/sysctl.conf << 'SYSCTL'
net.bridge.bridge-nf-call-iptables=1
net.bridge.bridge-nf-call-ip6tables=1
net.ipv4.ip_forward=1
fs.inotify.max_user_watches=524288
vm.max_map_count=262144
SYSCTL
sysctl -p

echo "=== Bootstrap complete for ${project_name} ==="
echo "Jenkins: http://$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4):8080"
