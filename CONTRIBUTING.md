# Contributing to FishID Studio

Thank you for your interest in **FishID Studio**! Contributions from researchers, marine biologists, fisheries scientists, and software engineers are very welcome (in English or Portuguese).

---

## 🧭 Issue-First Review Policy

FishID Studio receives a high volume of Pull Requests, including automated drive-by PRs. To keep reviews fair and fast, **we review Pull Requests that close an issue assigned to their author**:

1. **Pick an open issue** and comment `/assign` on it. A bot assigns the issue to you if nobody else has it (new contributors can hold up to 2 assigned issues at a time).
2. **Open your PR referencing the issue** with `Closes #<number>` in the description.
3. **CI must pass.** First-time contributors' workflows run after a maintainer approves them.
4. **Duplicates:** when several PRs target the same issue, the PR from the assigned contributor is reviewed; the others are closed with thanks.

PRs that do not meet these steps are labeled `needs-issue-assignment` by an automated check and are not reviewed until fixed.

> If FishID Studio is useful to you, a ⭐ on the repository or support via [GitHub Sponsors](https://github.com/sponsors/viniciusscience) is always appreciated, but it is **never** a requirement for review or merge.

---

## Ways to Contribute

- **Bug reports & edge cases:** report deck lighting, occlusion, calibration, or API issues using the [Bug Report template](.github/ISSUE_TEMPLATE/bug_report.yml).
- **New species & datasets:** suggest pelagic species or open datasets via [Feature Request](.github/ISSUE_TEMPLATE/feature_request.yml) or [GitHub Discussions](https://github.com/viniciusscience/fishid-studio/discussions).
- **Code & documentation improvements:** submit focused pull requests following the workflow below.

## Development Workflow

1. **Comment `/assign` on the issue you want to work on**, then read the [README.en.md](README.en.md) / [README.md](README.md) to understand the domain (ConvNeXt-Tiny species classification + YOLO-World / ByteTrack / SAM 2.1 Electronic Monitoring).
2. Fork the repository and create a branch from `main`:
   ```bash
   git checkout -b feat/my-improvement
   ```
3. Copy `.env.example` to `.env` (never commit `.env` or credentials).
4. Verify Python syntax and run the unit test suite before committing (same checks run by CI):
   ```bash
   python -m py_compile \
     backend/main.py \
     backend/storage.py \
     frontend/app.py \
     monitoramento_em.py \
     rodar_suite_benchmark.py \
     rastrear_peixes_auto.py \
     segmentar_peixes_auto.py
   python -m pytest -v
   ```
5. If your change affects the web UI or API, test locally with Docker:
   ```bash
   docker compose up --build
   ```
6. Open a pull request against `main` filling out the PR template.

## Licensing & Attribution

By contributing to FishID Studio, you agree that your contributions will be licensed under the repository's [MIT License](LICENSE).
