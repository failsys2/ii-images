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
