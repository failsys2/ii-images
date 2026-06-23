# Contributing

## Clone and run

See [SETUP.md](SETUP.md).

## Auth for push (`gh`)

```bash
gh auth login
gh auth status
```

## Create repo and push (first time)

```bash
gh repo create ii-images --public --source=. --remote=origin --push
```

Or if the repo already exists on GitHub:

```bash
git remote add origin https://github.com/YOUR_USER/ii-images.git
git push -u origin main
```

## SSH alternative

```bash
ssh-keygen -t ed25519 -C "ii-images" -f ~/.ssh/github_ii_images
# add ~/.ssh/github_ii_images.pub to GitHub → Settings → SSH keys
```

Do not commit tokens or `.env` with real secrets.

## CI

Push to `main` runs `.github/workflows/test.yml` (UI smoke tests in Docker).

## Branch ruleset (protect main)

**Важно:** в public repo и так **не может** пушить кто угодно — только collaborators. Ruleset добавляет: PR вместо прямого push, CI перед merge, запрет force-push и удаления `main`.

### Import (ты на этом экране)

1. Settings → Rules → **Rulesets** → **Import a ruleset**
2. Файл: [`.github/rulesets/protect-main.json`](../.github/rulesets/protect-main.json) из репо  
   или скачай raw с GitHub
3. Enforcement: **Active**
4. Save

### Что внутри

| Правило | Эффект |
|---------|--------|
| pull_request (0 reviews) | в `main` только через merge PR |
| required_status_checks `ui-smoke` | CI зелёный |
| non_fast_forward | без force push |
| deletion | нельзя удалить main |

### Как работать solo после ruleset

```bash
git checkout -b fix/something
git push -u origin fix/something
gh pr create --fill
gh pr merge --merge   # после зелёного CI
```

Bypass: Settings → Rulesets → добавь себя в bypass (если заебёт PR на каждый мелкий фикс).
