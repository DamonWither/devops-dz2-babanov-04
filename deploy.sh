#!/usr/bin/env bash

set -euo pipefail
cd "$(dirname "$0")"

VERSION=${1:?укажите версию: bash deploy.sh 5.0}
PREFIX=babanov-04
PORT=8012
REGISTRY=localhost:6004
IMAGE=$REGISTRY/$PREFIX/probe:$VERSION

# 1. Включение режима Swarm
if [ "$(docker info --format '{{.Swarm.LocalNodeState}}')" != active ]; then
    docker swarm init --advertise-addr eth0
fi

# 2. Создание собственного registry
if ! docker container inspect "$PREFIX-registry" > /dev/null 2>&1; then
    docker run -d \
        --name "$PREFIX-registry" \
        --restart unless-stopped \
        -p 127.0.0.1:6004:5000 \
        -v "$PREFIX-registry:/var/lib/registry" \
        registry:2
elif [ "$(docker inspect --format '{{.State.Running}}' "$PREFIX-registry")" != true ]; then
    docker start "$PREFIX-registry"
fi

until curl -sf "$REGISTRY/v2/" > /dev/null; do
    sleep 1
done

# 3. Сборка и отправка образа в registry
docker build --build-arg VERSION="$VERSION" -t "$IMAGE" .
docker push "$IMAGE"

# 4. Развёртывание стека
VERSION="$VERSION" docker stack deploy --detach=false -c stack.yaml "$PREFIX"

# 5. Ожидание ответа приложения
SECONDS=0

until curl -sf -m 2 "127.0.0.1:$PORT/notes" > /dev/null; do
    if [ "$SECONDS" -ge 90 ]; then
        echo "приложение не ответило за 90 секунд" >&2
        exit 1
    fi
    sleep 2
done

curl -s "127.0.0.1:$PORT/notes"; echo
