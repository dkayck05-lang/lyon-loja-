# Lyon Elegance: loja + painel do dono

## Como publicar (GitHub + Vercel)
1. Suba **esta pasta inteira** para um repositório no GitHub (pode ser privado). Não existe `dist` nem chave nenhuma nos arquivos.
2. Na Vercel: **Add New > Project**, escolha o repositório e, **antes de clicar em Deploy**, abra **Environment Variables** e cadastre:

| Variável | Obrigatória | Valor |
|---|---|---|
| `SUPABASE_URL` | sim | `https://SEU-PROJETO.supabase.co` |
| `SUPABASE_KEY` | sim | chave **pública** (publishable / anon). **Nunca** a `service_role` nem a `secret`: o build recusa. |
| `ADMIN_EMAIL` | não | e-mail interno do dono (padrão `dono@lyonelegance.example`; precisa ser o mesmo do SQL e do usuário no Supabase) |
| `LOJA_RAZAO` | recomendada | razão social (aparece na Política e nos Termos) |
| `LOJA_CNPJ` | recomendada | CNPJ ou CPF |
| `LOJA_EMAIL` | recomendada | e-mail de contato / encarregado de dados |
| `LOJA_CIDADE` | recomendada | cidade/UF (foro) |
| `LOJA_END` | recomendada | endereço |
| `LOJA_WHATS` | recomendada | WhatsApp da loja |

3. Clique em **Deploy**. Para mudar qualquer variável depois: Settings > Environment Variables e **Redeploy**.
4. No Supabase (SQL Editor), rode `supabase/lyon-supabase.sql` e crie o usuário do dono em Authentication > Users (Auto Confirm User). A senha secreta é a dele e fica só no Supabase, com hash.

## Como atualizar o site
Substitua `src/index.html` no GitHub. A Vercel republica sozinha. Os dados ficam no Supabase.

## Segurança: o que está e o que não está protegido
- A chave pública do Supabase **não pode ser escondida** de quem abre o site (o navegador precisa dela). Quem protege os dados são as regras (RLS) do `lyon-supabase.sql`: cliente só cria pedido; só o dono lê e altera o resto. Por isso o build recusa chave secreta e a chave fica nas variáveis da Vercel, fora do GitHub.
- Senha do dono: guardada pelo Supabase Auth (hash bcrypt no servidor). Nada de senha no código.
- HTTPS: a Vercel redireciona http para https; o site também reforça no navegador; cabeçalho HSTS ativo.
- Cabeçalhos de segurança e CSP em `vercel.json`. Se for adicionar Google Analytics, Meta Pixel ou outro script, inclua o domínio dele no `script-src`/`connect-src` e só carregue depois do consentimento (`window.lyonAllow('analytics')`).
- Robôs: campo-isca, tempo mínimo, limite por navegador, validação e limite de pedidos no banco, limite de tentativas no login. Para proteção forte (CAPTCHA/Turnstile) é preciso um passo extra no servidor.
- Revise a Política de Privacidade e os Termos com um advogado antes de divulgar.
