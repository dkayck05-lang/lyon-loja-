// Gera dist/index.html trocando os marcadores pelas variáveis de ambiente da Vercel.
// Assim a URL e a chave do Supabase não ficam gravadas no repositório do GitHub.
const fs = require('fs');
const E = process.env;

function fail(msg) { console.error('\nERRO NO BUILD: ' + msg + '\n'); process.exit(1); }

if (!E.SUPABASE_URL || !E.SUPABASE_KEY) {
  fail('Defina as variáveis SUPABASE_URL e SUPABASE_KEY na Vercel (Settings > Environment Variables).');
}

// Nunca aceitar chave secreta no site
const key = E.SUPABASE_KEY.trim();
if (/^sb_secret_/i.test(key)) fail('SUPABASE_KEY é uma chave SECRETA. Use só a chave pública (publishable/anon).');
try {
  const part = key.split('.')[1];
  if (part) {
    const role = JSON.parse(Buffer.from(part, 'base64url').toString()).role;
    if (role === 'service_role') fail('SUPABASE_KEY é a service_role (secreta). Use só a chave pública (anon).');
  }
} catch (e) { /* chave não é JWT: tudo bem (formato sb_publishable_) */ }

// aceita a URL com /rest/v1/ no final e limpa
const url = E.SUPABASE_URL.trim().replace(/\/rest\/v1\/?$/i, '').replace(/\/+$/, '');
if (!/^https:\/\/[a-z0-9-]+\.supabase\.co$/i.test(url)) fail('SUPABASE_URL deve ser do tipo https://xxxx.supabase.co');

// valor seguro para dentro de uma string JS entre aspas simples
const js = (s) => String(s).replace(/\\/g, '\\\\').replace(/'/g, "\\'").replace(/</g, '\\x3c').replace(/\r?\n/g, ' ');
const pend = (label) => '[PREENCHER: ' + label + ']';

const map = {
  __SUPABASE_URL__: url,
  __SUPABASE_KEY__: key,
  __ADMIN_EMAIL__: (E.ADMIN_EMAIL || 'dono@lyonelegance.example').trim(),
  __LOJA_RAZAO__: E.LOJA_RAZAO || pend('razão social'),
  __LOJA_CNPJ__: E.LOJA_CNPJ || pend('CNPJ ou CPF'),
  __LOJA_EMAIL__: E.LOJA_EMAIL || pend('e-mail de contato'),
  __LOJA_CIDADE__: E.LOJA_CIDADE || pend('cidade/UF'),
  __LOJA_END__: E.LOJA_END || pend('endereço'),
  __LOJA_WHATS__: E.LOJA_WHATS || pend('WhatsApp'),
};

let html = fs.readFileSync('src/index.html', 'utf8');
for (const [k, v] of Object.entries(map)) html = html.split(k).join(js(v));
if (/__[A-Z_]+__/.test(html.replace(/data:[^"')]+/g, ''))) fail('Sobrou algum marcador sem substituir.');

fs.mkdirSync('dist', { recursive: true });
fs.writeFileSync('dist/index.html', html);
fs.writeFileSync('dist/robots.txt', 'User-agent: *\nAllow: /\n');
console.log('Build ok: dist/index.html (' + Math.round(html.length / 1024) + ' KB)');
