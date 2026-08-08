#!/bin/bash

if lspci | grep -i nvidia > /dev/null; then
    echo "NVIDIA GPU найдена, устанавливаю драйверы и окружение"

    wget https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2404/x86_64/cuda-keyring_1.1-1_all.deb

    dpkg -i cuda-keyring_1.1-1_all.deb
    apt update

    apt install git ipmitool stress-ng prometheus gcc nvtop nvidia-driver-590-server-open datacenter-gpu-manager-4-cuda13 lm-sensors htop datacenter-gpu-manager-exporter cmake cuda-toolkit-13 cudnn9-cuda-13 unzip docker.io docker-compose-v2 docker-buildx -y

    echo 'export PATH=/usr/local/cuda/bin:$PATH' >> ~/.bashrc
    source ~/.bashrc

    cat <<EOL > /lib/systemd/system/dcgm-exporter.service
[Unit]
Description=DCGM Exporter

[Service]
User=root
ExecStart=/usr/bin/dcgm-exporter

[Install]
WantedBy=multi-user.target
EOL

    sed -i 's/^# DCGM_/DCGM_/' /etc/dcgm-exporter/default-counters.csv

    systemctl daemon-reload
    systemctl enable dcgm-exporter
    systemctl start dcgm-exporter
    systemctl status dcgm-exporter

    apt install -y nvidia-container-toolkit
    nvidia-ctk runtime configure --runtime=docker
    systemctl restart docker

    git clone https://github.com/wilicc/gpu-burn.git
    cd gpu-burn

    docker build -t gpu-burn .

    echo "Включаю режим performance"
    apt install linux-tools-common linux-tools-$(uname -r) -y
    cpupower frequency-set -g performance

    echo "Пауза 1 минута перед запуском тестов"
    sleep 60

    echo "Запускаю тесты CPU и GPU параллельно"
    stress-ng --cpu $(( $(nproc) * 2 )) --io 8 --vm 1 --vm-bytes 90% --timeout 3h --metrics-brief &
    ( docker run --rm --gpus all gpu-burn 3600; docker run --rm --gpus all gpu-burn -d 3600; docker run --rm --gpus all gpu-burn -tc 3600 ) &
    wait
else
    echo "NVIDIA GPU не найдена, запускаю нагрузочный тест CPU"

    apt install -y prometheus lm-sensors ipmitool stress-ng
    apt install -y linux-tools-common linux-tools-$(uname -r)
    cpupower frequency-set -g performance

    stress-ng --cpu $(( $(nproc) * 2 )) --io 8 --vm 1 --vm-bytes 90% --timeout 1h --metrics-brief

    wget https://download.mersenne.ca/gimps/v30/30.19/p95v3019b20.linux64.tar.gz
    tar -xvf p95v3019b20.linux64.tar.gz
    echo -e "n\n\n\n\n\n\n" | timeout 1h nice -n 19 ./mprime
fi
