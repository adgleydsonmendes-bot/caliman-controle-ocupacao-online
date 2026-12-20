# Caliman — Controle de Ocupação (versão online)

Aplicação web com login, banco de dados Supabase e permissões por perfil.

## Perfis e permissões
- **Fiscal / Motorista (`operator`)**: faz lançamentos e consulta somente os próprios registros.
- **Coordenação (`coordination`)**: consulta todos os lançamentos e administra cadastros de ônibus e rotas.
- O banco impede que um usuário comum altere seu próprio perfil ou atribua a si mesmo o papel de coordenação.
- O usuário autenticado é gravado automaticamente em `created_by`.

## Arquivos
- `index.html`: aplicação web.
- `database.sql`: estrutura do banco, gatilho de criação de perfil e políticas RLS.
- `.gitignore`: evita envio acidental de arquivos locais/segredos.
- `modelo_importacao.csv`: cabeçalho de exemplo para relatórios.

## Configuração do Supabase
1. Crie um projeto em https://supabase.com/.
2. Abra **SQL Editor** e execute todo o conteúdo de `database.sql`.
3. Abra **Project Settings > API** (ou **Connect**) e copie:
   - Project URL
   - Publishable key (ou chave `anon` pública legada)
4. No `index.html`, substitua:
   - `COLE_AQUI_A_URL_DO_SEU_PROJETO`
   - `COLE_AQUI_A_CHAVE_PUBLICA_ANON`
5. Nunca use a chave `service_role` ou uma chave secreta no navegador ou no GitHub.
6. Em **Authentication > Providers > Email**, mantenha habilitado o provedor de e-mail.
7. Em **Authentication > URL Configuration**, configure o endereço local/de produção permitido.
8. Em **Authentication > Users**, convide/crie os fiscais, motoristas e a coordenação. Não há cadastro público na tela.

## Dar permissão à coordenação
Todos os usuários criados pelo fluxo normal recebem `operator`.
Depois de criar o usuário da coordenação, execute no SQL Editor, substituindo o e-mail:

```sql
update public.profiles
set role = 'coordination'
where id = (
  select id from auth.users
  where email = 'COLOQUE_O_EMAIL_DA_COORDENACAO'
);
```

Confirme:
```sql
select u.email, p.role
from auth.users u
join public.profiles p on p.id = u.id;
```

## Testar localmente
Abra `index.html` no navegador depois de preencher URL e chave pública. Para evitar restrições de módulos do navegador, rode um servidor local, por exemplo com Python:

```bash
python -m http.server 8000
```
Acesse `http://localhost:8000`.

## Publicar no GitHub Pages
1. Crie um repositório privado ou público, conforme a política da empresa.
2. Envie `index.html`, `database.sql`, `README.md`, `.gitignore` e `modelo_importacao.csv`.
3. Em **Settings > Pages**, selecione **Deploy from a branch**, branch `main`, pasta `/ (root)`.
4. Copie o endereço publicado e adicione-o em **Authentication > URL Configuration** do Supabase como Site URL/Redirect URL.

## Observações de segurança e operação
- RLS está habilitado nas quatro tabelas.
- Não coloque dados pessoais desnecessários nos campos de observação.
- Esta é uma base inicial. Antes de produção, validar com TI/Segurança da Informação, configurar domínio corporativo, política de backup, MFA, gestão de usuários, auditoria e retenção.
- A tela mostra até 5.000 lançamentos mais recentes por usuário/consulta nesta primeira versão. Para grandes volumes, implementar paginação e relatórios agregados no banco.
- O sistema registra cada linha como uma viagem. A ocupação é `passageiros / capacidade_snapshot * 100`; a capacidade somada no painel é por viagem, não por frota única.
