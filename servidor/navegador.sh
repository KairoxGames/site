#!/bin/bash
# Deixa quem joga pelo navegador entrar no servidor do Caropa Truco Pro. Rode uma vez, depois do instalar.sh.
# Uso, dentro da máquina:  curl -fsSL https://kairoxgames.github.io/site/servidor/navegador.sh | sudo bash
# Instala o Caddy, que cuida do certificado de https e repassa a conexão para o jogo, na mesma máquina.
set -euo pipefail

NOME="${NOME:-jogo.caropatrucopro.com.br}"
PORTA=8910

[ "$(id -u)" = 0 ] || { echo "Rode com sudo."; exit 1; }

echo "1/3 Conferindo o endereço $NOME..."
MEU=$(curl -4 -fsS -m 10 https://api.ipify.org)
DELE=$(getent ahostsv4 "$NOME" | awk 'NR==1{print $1}' || true)
if [ "$DELE" != "$MEU" ]; then
  echo "O endereço $NOME ainda não aponta para esta máquina."
  echo "No Registro.br, crie: tipo A, nome jogo, dados $MEU. Ele aponta agora para: ${DELE:-nada}"
  echo "Depois de criar, pode levar algumas horas. Rode este comando de novo mais tarde."
  exit 1
fi

echo "2/3 Instalando o Caddy..."
if ! command -v caddy >/dev/null; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y -qq debian-keyring debian-archive-keyring apt-transport-https curl gnupg >/dev/null
  curl -1fsSL https://dl.cloudsmith.io/public/caddy/stable/gpg.key | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1fsSL https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt > /etc/apt/sources.list.d/caddy-stable.list
  chmod o+r /usr/share/keyrings/caddy-stable-archive-keyring.gpg /etc/apt/sources.list.d/caddy-stable.list
  apt-get update -qq
  apt-get install -y -qq caddy >/dev/null
fi
for p in 80 443; do
  iptables -C INPUT -p tcp --dport $p -j ACCEPT 2>/dev/null || iptables -I INPUT 1 -p tcp --dport $p -j ACCEPT
done
[ -f /etc/caddy/Caddyfile ] && [ ! -f /etc/caddy/Caddyfile.original ] && cp /etc/caddy/Caddyfile /etc/caddy/Caddyfile.original
cat > /etc/caddy/Caddyfile <<FIM
$NOME {
	reverse_proxy https://127.0.0.1:$PORTA {
		transport http {
			tls_insecure_skip_verify
			versions 1.1
		}
	}
}
FIM
caddy validate --config /etc/caddy/Caddyfile >/dev/null 2>&1 || { echo "A configuração do Caddy não passou."; exit 1; }
systemctl enable -q caddy
systemctl restart caddy

echo "3/3 Esperando o certificado (até 2 minutos)..."
for _ in $(seq 40); do
  # Só interessa o certificado valer: o jogo não responde a visitas comuns.
  if curl -s -o /dev/null -m 5 "https://$NOME/"; then
    echo; echo "PRONTO! Quem joga pelo navegador já consegue entrar."; exit 0
  fi
  sleep 3
done
echo "O certificado não saiu. Confira no Lightsail, em Networking, se as portas 80 e 443 (TCP) estão liberadas."
echo "Se estiverem, mande o resultado de:  sudo journalctl -u caddy -n 30 --no-pager"
exit 1
