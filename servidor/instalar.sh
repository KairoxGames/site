#!/bin/bash
# Instala (ou atualiza) o servidor do Caropa Truco Pro num Linux com systemd, como o Ubuntu da Amazon Lightsail.
# Uso, dentro da máquina:  curl -fsSL https://kairoxgames.github.io/site/servidor/instalar.sh | sudo bash
set -euo pipefail

SITE="${SITE:-https://kairoxgames.github.io/site}"
PASTA=/opt/caropa
PORTA=8910
GODOT=4.8-stable          # troque junto com os códigos abaixo quando mudar a versão do Godot do jogo

[ "$(id -u)" = 0 ] || { echo "Rode com sudo."; exit 1; }
case "$(uname -m)" in
  x86_64)  ARQ=linux.x86_64; SOMA=3b56f9fe8f0ea24c9af9ed820d6f7897664aef4aa0fba5fa8cfc2ed6022782bba1a7a1ca69b940e680b0e942b3e154c651db1609c9eb9c96f31f2fad8352193b ;;
  aarch64) ARQ=linux.arm64;  SOMA=c137be7214ece88592209cb92d9b6e23c841941a2ddd919469232cff6acd284d9122cdec958bc791277da62b0520d828c370894601cbffc087054bcfa90a289c ;;
  *) echo "Processador não suportado: $(uname -m)"; exit 1 ;;
esac

echo "1/4 Preparando..."
faltam=()
for c in curl unzip iptables; do command -v $c >/dev/null || faltam+=($c); done
ldconfig -p | grep -q libfontconfig.so.1 || faltam+=(libfontconfig1)
if [ ${#faltam[@]} -gt 0 ]; then
  apt-get update -qq
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq "${faltam[@]}" >/dev/null
fi
id caropa >/dev/null 2>&1 || useradd --system --create-home --home-dir /var/lib/caropa --shell /usr/sbin/nologin caropa
mkdir -p $PASTA

echo "2/4 Baixando o Godot $GODOT..."
if [ "$(cat $PASTA/godot.txt 2>/dev/null || true)" != "$SOMA" ]; then
  tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
  curl -fL --retry 3 -sS -o "$tmp/g.zip" "https://github.com/godotengine/godot/releases/download/$GODOT/Godot_v${GODOT}_$ARQ.zip"
  echo "$SOMA  $tmp/g.zip" | sha512sum -c --quiet || { echo "O download do Godot veio errado. Rode de novo."; exit 1; }
  unzip -q -o "$tmp/g.zip" -d "$tmp"
  install -m 755 "$tmp/Godot_v${GODOT}_$ARQ" $PASTA/godot
  echo "$SOMA" > $PASTA/godot.txt
fi
curl -fsSL --retry 3 -o $PASTA/atualizar.gd "$SITE/servidor/atualizar.gd"

# Troca a versão do jogo só depois que a nova está inteira no disco.
cat > $PASTA/atualizar.sh <<FIM
#!/bin/bash
set -u
cd $PASTA
saida=\$(runuser -u caropa -- env HOME=/var/lib/caropa $PASTA/godot --headless --script $PASTA/atualizar.gd -- "$SITE" /var/lib/caropa/baixados 2>&1 | grep -E '^(IGUAL|NOVA|ERRO) ' | tail -1)
echo "\${saida:-ERRO o atualizador nao respondeu}"
B=/var/lib/caropa/baixados
if [[ "\$saida" == NOVA* ]]; then
  systemctl stop caropa 2>/dev/null
  rm -rf \$B/jogo-velho
  [ -d \$B/jogo ] && mv \$B/jogo \$B/jogo-velho
  mv \$B/jogo-novo \$B/jogo && mv \$B/marca-nova.txt \$B/marca.txt
  rm -rf \$B/jogo-velho
  systemctl start caropa
fi
[[ "\$saida" == NOVA* || "\$saida" == IGUAL* ]]
FIM

# Alguns servidores (como os da Oracle) vêm com um firewall próprio, além do firewall do site deles.
cat > $PASTA/porta.sh <<FIM
#!/bin/bash
iptables -C INPUT -p tcp --dport $PORTA -j ACCEPT 2>/dev/null || iptables -I INPUT 1 -p tcp --dport $PORTA -j ACCEPT
FIM
chmod 755 $PASTA/*.sh

cat > /etc/systemd/system/caropa.service <<FIM
[Unit]
Description=Servidor do Caropa Truco Pro
After=network-online.target
Wants=network-online.target

[Service]
User=caropa
Environment=HOME=/var/lib/caropa
ExecStartPre=+$PASTA/porta.sh
ExecStart=$PASTA/godot --headless --path /var/lib/caropa/baixados/jogo -- --servidor
Restart=always
RestartSec=5
NoNewPrivileges=true
ProtectSystem=strict
ReadWritePaths=/var/lib/caropa
PrivateTmp=true

[Install]
WantedBy=multi-user.target
FIM
cat > /etc/systemd/system/caropa-atualizar.service <<FIM
[Unit]
Description=Procura versao nova do Caropa Truco Pro
After=network-online.target

[Service]
Type=oneshot
ExecStart=$PASTA/atualizar.sh
FIM
cat > /etc/systemd/system/caropa-atualizar.timer <<FIM
[Unit]
Description=Procura versao nova do Caropa Truco Pro a cada 5 minutos

[Timer]
OnBootSec=2min
OnUnitActiveSec=5min

[Install]
WantedBy=timers.target
FIM

echo "3/4 Baixando o jogo..."
mkdir -p /var/lib/caropa/baixados && chown -R caropa:caropa /var/lib/caropa
systemctl daemon-reload
systemctl enable -q caropa
$PASTA/atualizar.sh
systemctl restart caropa
systemctl enable -q --now caropa-atualizar.timer

echo "4/4 Conferindo..."
for _ in $(seq 20); do
  if (exec 3<>/dev/tcp/127.0.0.1/$PORTA) 2>/dev/null; then
    IP=$(curl -4 -fsS -m 10 https://api.ipify.org || echo "o IP publico da maquina")
    echo
    echo "PRONTO! O servidor esta no ar. Endereco para os jogadores: $IP"
    echo "Se ninguem de fora conseguir entrar, falta liberar a porta TCP $PORTA no firewall do site onde voce alugou a maquina."
    exit 0
  fi
  sleep 1
done
echo "O servidor nao abriu. Mande o resultado de:  sudo journalctl -u caropa -n 40 --no-pager"
exit 1
