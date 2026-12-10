#!/usr/bin/env bash
set -Eeuo pipefail

for command in git docker sudo curl mktemp tee tar; do
    command -v "$command" >/dev/null || {
        printf 'Falta una herramienta existente: %s. No se instalara nada.\n' "$command" >&2
        exit 1
    }
done

sudo -v
sudo docker version
work="$(mktemp -d /tmp/proyecto-final-docker.XXXXXXXX)"
exec > >(tee "$work/resultado-docker-vm.txt") 2>&1
nonce="$(date +%s)-$$"
network_id=""
chao_id=""
hola_id=""
cleanup() {
    local rc=$?
    trap - EXIT
    for id in "$hola_id" "$chao_id"; do
        if [ -n "$id" ]; then
            sudo docker logs "$id" || {
                printf 'No se pudieron obtener los logs del contenedor propio %s.\n' "$id" >&2
                [ "$rc" -ne 0 ] || rc=1
            }
            sudo docker rm -f "$id" || {
                printf 'No se pudo eliminar el contenedor propio %s.\n' "$id" >&2
                [ "$rc" -ne 0 ] || rc=1
            }
        fi
    done
    if [ -n "$network_id" ]; then
        sudo docker network rm "$network_id" || {
            printf 'No se pudo eliminar la red propia %s.\n' "$network_id" >&2
            [ "$rc" -ne 0 ] || rc=1
        }
    fi
    printf 'EXIT_CODE=%s\nEVIDENCIA=%s/resultado-docker-vm.txt\n' "$rc" "$work"
    exit "$rc"
}
trap cleanup EXIT

printf 'ENTORNO=VM_LINUX_POR_SSH\nFECHA=%s\n' "$(date -Is)"
printf 'Esta prueba NO es Docker local en Windows.\n'
sudo docker version
export GIT_TERMINAL_PROMPT=0
git -c credential.helper= clone --depth 1 https://github.com/GaloRecalde4256/evaluacion-chao.git "$work/evaluacion-chao"
git -c credential.helper= clone --depth 1 https://github.com/GaloRecalde4256/evaluacion-hola.git "$work/evaluacion-hola"
printf 'SHA_CHAO=%s\n' "$(git -C "$work/evaluacion-chao" rev-parse HEAD)"
printf 'SHA_HOLA=%s\n' "$(git -C "$work/evaluacion-hola" rev-parse HEAD)"
chao_image="proyecto-final-validacion-chao:$nonce"
hola_image="proyecto-final-validacion-hola:$nonce"
tar -C "$work/evaluacion-chao" --exclude=.git -cf - . | sudo docker build -t "$chao_image" -
tar -C "$work/evaluacion-hola" --exclude=.git -cf - . | sudo docker build -t "$hola_image" -
network_id="$(sudo docker network create "pf-validacion-$nonce")"
chao_id="$(sudo docker run -d --name "pf-chao-$nonce" --network "$network_id" \
    --network-alias chao-prueba --user 1001230000:0 \
    -p 127.0.0.1::8000 "$chao_image")"
hola_id="$(sudo docker run -d --name "pf-hola-$nonce" --network "$network_id" \
    --user 1001230000:0 -e CHAO_URL=http://chao-prueba:8000/chao \
    -p 127.0.0.1::8000 "$hola_image")"
chao_address="$(sudo docker port "$chao_id" 8000/tcp)"
hola_address="$(sudo docker port "$hola_id" 8000/tcp)"
check_http() {
    local url="$1" expected="$2" response
    response="$(curl --fail --silent --show-error --retry 10 --retry-all-errors \
        --retry-delay 1 --retry-max-time 30 --max-time 10 \
        --write-out '\n%{http_code}' "$url")"
    if [ "$response" != "$expected"$'\n200' ]; then
        printf 'FALLO: %s; esperado HTTP 200 y %s; recibido: %s\n' "$url" "$expected" "$response" >&2
        return 1
    fi
    printf 'PASS: %s -> HTTP 200; cuerpo exacto: %s\n' "$url" "$expected"
}
check_http "http://$chao_address/live" ok
check_http "http://$chao_address/chao" chao
check_http "http://$hola_address/live" ok
check_http "http://$hola_address/hola" chao
sudo docker exec -i "$hola_id" python - <<'PY'
from urllib.request import urlopen

for path, expected in [("/live", "ok"), ("/chao", "chao")]:
    url = "http://chao-prueba:8000" + path
    with urlopen(url, timeout=10) as response:
        body = response.read().decode()
        assert response.status == 200 and body == expected, (url, response.status, body)
        print(f"PASS: DNS interno desde hola: {url} -> HTTP 200; cuerpo exacto: {body}")
PY
printf 'RESULTADO=OK\nCOMPROBACIONES_HTTP=6\nUID=1001230000:0\n'
printf 'IMAGEN_CHAO=%s\nIMAGEN_HOLA=%s\n' "$chao_image" "$hola_image"
printf 'Se conservan las imagenes, los clones y la evidencia en %s.\n' "$work"
