// ---------- O que você pode mudar ----------
// Trailer: cole aqui o código do vídeo no YouTube. Em https://youtu.be/ABC123xyz_0 o código é ABC123xyz_0.
// Enquanto estiver vazio, a parte do trailer não aparece na página.
const TRAILER = "";

// Contas: o mesmo Supabase do jogo. Só a chave pública pode ficar aqui, nunca a secreta.
const SUPABASE = "https://fylsmnmxkhvgnbrygvxb.supabase.co";
const CHAVE = "sb_publishable_n3DXRipm235BwwTRrEyZMw_hgncvU-Y";
const VERSAO_DO_AVISO = "1";   // a mesma do jogo (CriarConta.gd)
const IDADE_MINIMA = 18;

const $ = (s) => document.querySelector(s);

// ---------- Downloads ----------
const aparelho = navigator.userAgent;
const android = /Android/i.test(aparelho);
if (android) {   // no celular, o Android vem primeiro e em destaque
  $("#baixar").prepend($("#baixar [data-baixa=android]"));
  document.querySelectorAll("#baixar .botao").forEach((b) => b.classList.toggle("outro"));
}
if (/iPhone|iPad|Macintosh/i.test(aparelho)) $("#outro-aparelho").hidden = false;
document.querySelectorAll("[data-baixa]").forEach((b) => b.addEventListener("click", () => {
  for (const qual of ["windows", "android"]) $("#passos-" + qual).hidden = qual !== b.dataset.baixa;
  if (!b.closest("#baixar")) $("#passos-" + b.dataset.baixa).scrollIntoView({ block: "center" });
}));

// ---------- Trailer ----------
if (/^[\w-]{11}$/.test(TRAILER)) {
  const parte = $("#trailer"), botao = parte.querySelector("button");
  botao.querySelector("img").src = "img/trailer.webp";
  botao.addEventListener("click", () => {   // o YouTube só entra na página quando a pessoa aperta o play
    const v = document.createElement("iframe");
    v.src = `https://www.youtube-nocookie.com/embed/${TRAILER}?autoplay=1&rel=0`;
    v.title = "Trailer do Caropa Truco Pro";
    v.allow = "autoplay; encrypted-media; picture-in-picture; fullscreen";
    v.allowFullscreen = true;
    botao.replaceWith(v);
  });
  parte.hidden = false;
}

// ---------- A rua anoitece conforme a página rola ----------
const rua = $("#rua");
let pedido = 0;
function anoitecer() {
  pedido = 0;
  const r = rua.getBoundingClientRect();
  const quanto = 1 - (r.top + r.height * 0.5) / innerHeight;      // 0 = acabou de entrar, 1 = saindo por cima
  rua.style.setProperty("--escuro", Math.min(Math.max((quanto - 0.3) / 0.35, 0), 1).toFixed(3));
}
addEventListener("scroll", () => { pedido = pedido || requestAnimationFrame(anoitecer); }, { passive: true });
addEventListener("resize", anoitecer);
anoitecer();

// ---------- Versão ----------
fetch("versao.json").then((r) => r.json()).then((v) => { $("#versao").textContent = " " + v.versao; }).catch(() => {});

// ---------- Cadastro (o mesmo do jogo e do launcher) ----------
const ERROS = {
  user_already_exists: ["email", "Já existe uma conta com esse e-mail."],
  email_exists: ["email", "Já existe uma conta com esse e-mail."],
  weak_password: ["senha", "Essa senha é fraca. Escolha outra."],
  email_address_invalid: ["email", "Esse e-mail não é válido."],
  validation_failed: ["", "Confira o e-mail e a senha."],
  signup_disabled: ["", "A criação de contas está desligada no momento."],
  over_request_rate_limit: ["", "Muitas tentativas seguidas. Espere alguns minutos."],
  over_email_send_rate_limit: ["", "Muitos cadastros agora. Tente de novo mais tarde."],
};
const form = $("#cadastro");
const campo = (n) => form.elements[n];

function lerData(texto) {   // "25/08/1995" -> "1995-08-25". Data que não existe -> ""
  const a = /^(\d{2})\/?(\d{2})\/?(\d{4})$/.exec(texto.trim());
  if (!a) return "";
  const [, d, m, y] = a, data = new Date(Date.UTC(+y, m - 1, +d));
  return +y >= 1900 && data.getUTCDate() === +d && data.getUTCMonth() === m - 1 ? `${y}-${m}-${d}` : "";
}
function idade(data) {
  const [y, m, d] = data.split("-").map(Number), h = new Date();
  return h.getFullYear() - y - ((h.getMonth() + 1) * 100 + h.getDate() < m * 100 + d ? 1 : 0);
}
function lerTelefone(texto) {   // "(11) 91234-5678" -> "+5511912345678". null = inválido
  texto = texto.trim();
  if (!texto) return "";
  let n = texto.replace(/\D/g, "");
  if (!texto.startsWith("+")) {
    if (n.length !== 10 && n.length !== 11) return null;
    n = "55" + n;
  }
  return n.length < 10 || n.length > 15 || n.startsWith("0") ? null : "+" + n;
}
const REGRAS = {
  nome: () => /^[A-Za-z0-9_]{3,16}$/.test(campo("nome").value.trim()) ? "" : "Use de 3 a 16 letras sem acento, números ou _.",
  email: () => /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(campo("email").value.trim()) ? "" : "Confira o e-mail.",
  senha: () => campo("senha").value.length >= 6 ? "" : "A senha precisa ter 6 ou mais caracteres.",
  repetir: () => campo("repetir").value === campo("senha").value ? "" : "As duas senhas estão diferentes.",
  nascimento: () => {
    const d = lerData(campo("nascimento").value);
    return !d ? "Escreva assim: 25/08/1995." : idade(d) < IDADE_MINIMA ? `É preciso ter ${IDADE_MINIMA} anos ou mais.` : "";
  },
  telefone: () => lerTelefone(campo("telefone").value) === null ? "Confira o telefone, com DDD, ou deixe em branco." : "",
  aceite: () => campo("aceite").checked ? "" : "Marque para criar a conta.",
};
function dizer(nome, texto, bom = false) {
  const e = $("#e-" + nome);
  e.textContent = texto;
  e.classList.toggle("bom", bom);
  campo(nome).setAttribute("aria-invalid", texto && !bom ? "true" : "false");
}
async function pedir(caminho, corpo) {
  const r = await fetch(SUPABASE + caminho, { method: "POST", headers: { apikey: CHAVE, "Content-Type": "application/json" }, body: JSON.stringify(corpo), signal: AbortSignal.timeout(15000) });
  return { codigo: r.status, dados: await r.json().catch(() => null) };
}
async function nomeLivre() {
  const nome = campo("nome").value.trim();
  const r = await pedir("/rest/v1/rpc/nome_livre", { p_nome: nome });
  if (r.codigo !== 200) throw new Error("nome_livre " + r.codigo);
  return r.dados === true;
}

for (const nome in REGRAS) {
  campo(nome).addEventListener(nome === "aceite" ? "change" : "blur", () => {
    if (nome !== "aceite" && !campo(nome).value) return;
    const erro = REGRAS[nome]();
    dizer(nome, erro);
    if (nome === "nome" && !erro) {
      const antes = campo("nome").value;
      nomeLivre().then((livre) => { if (campo("nome").value === antes) dizer("nome", livre ? "Esse nome está livre." : "Esse nome já está em uso. Escolha outro.", livre); }).catch(() => {});
    }
  });
}
campo("nascimento").addEventListener("input", (ev) => {   // põe as barras sozinho
  if (ev.inputType && ev.inputType.startsWith("delete")) return;
  const n = ev.target.value.replace(/\D/g, "").slice(0, 8);
  ev.target.value = n.length > 4 ? `${n.slice(0, 2)}/${n.slice(2, 4)}/${n.slice(4)}` : n.length > 2 ? `${n.slice(0, 2)}/${n.slice(2)}` : n;
});
$("#ver").addEventListener("change", (ev) => { for (const n of ["senha", "repetir"]) campo(n).type = ev.target.checked ? "text" : "password"; });

form.addEventListener("submit", async (ev) => {
  ev.preventDefault();
  const botao = form.querySelector("button"), geral = $("#geral");
  if (botao.disabled) return;
  geral.textContent = "";
  let primeiro = null;
  for (const nome in REGRAS) {
    const erro = REGRAS[nome]();
    dizer(nome, erro);
    if (erro && !primeiro) primeiro = nome;
  }
  if (primeiro) return campo(primeiro).focus();
  if (campo("site").value) return;   // só um robô preenche este
  botao.disabled = true;
  botao.textContent = "Criando a conta...";
  const apelido = campo("nome").value.trim();
  try {
    if (!await nomeLivre()) {
      dizer("nome", "Esse nome já está em uso. Escolha outro.");
      campo("nome").focus();
      return;
    }
    const r = await pedir("/auth/v1/signup", {
      email: campo("email").value.trim(),
      password: campo("senha").value,
      data: { nome: apelido, telefone: lerTelefone(campo("telefone").value), nascimento: lerData(campo("nascimento").value), aceite: VERSAO_DO_AVISO },
    });
    if (r.codigo === 200) {
      form.reset();
      form.hidden = true;
      $("#quem").textContent = apelido;
      $("#pronta").hidden = false;
      $("#pronta").focus();
      return;
    }
    const [onde, texto] = ERROS[r.dados?.error_code || r.dados?.code] || ["", `O cadastro foi recusado (erro ${r.codigo}). Tente de novo daqui a pouco.`];
    if (onde) { dizer(onde, texto); campo(onde).focus(); } else geral.textContent = texto;
  } catch (e) {
    geral.textContent = "Não consegui falar com o servidor de contas. Confira a internet e tente de novo.";
  } finally {
    botao.disabled = false;
    botao.textContent = "Criar conta";
  }
});
