# Contributing to the Project

## Conventions

- **Language**: all content (comments, documentation, commits) must be in **English**
- **YAML indentation**: 2 spaces
- **Commits**: follow the format `type: description in English`
  - `feat:` new feature
  - `fix:` bug fix
  - `docs:` documentation
  - `refactor:` refactoring without functional change
  - `chore:` maintenance, dependencies, tools

## Proposing a Change

1. Fork the repository
2. Create a branch: `git checkout -b feature/my-change`
3. Commit
4. Push and open a Pull Request

## Reporting an Issue

Open a GitHub issue with:
- Description of the problem
- Expected vs actual behavior
- Output of `kubectl get nodes` and `kubectl get pods -A`
