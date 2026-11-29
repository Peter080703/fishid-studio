# Changelog — FishID Studio

Todas as mudanças notáveis deste projeto são documentadas neste arquivo.

## [1.1.0] — 2026-11-29

### Adicionado
- **Exportação Darwin Core / OBIS (#172):** módulo `backend/darwin_core.py` com WoRMS AphiaIDs oficiais para as 10 espécies pelágicas, endpoint `POST /export/darwin-core`, botão de download na aba EM do frontend e comando `fishid export-obis`.
- **Grad-CAM na API (#169):** novo endpoint `POST /predict/gradcam` retornando a classificação e o mapa de calor Grad-CAM em PNG base64.
- **Notebook Google Colab para novas espécies:** [`notebooks/Train_Your_Own_Species_FishID.ipynb`](notebooks/Train_Your_Own_Species_FishID.ipynb) para treinar o ConvNeXt-Tiny com espécies próprias, gerar matriz de confusão / F1 por espécie e exportar `modelo.keras`.
- **Pacote instalável `fishid` CLI:** `pyproject.toml` + `fishid/cli.py` com os comandos `fishid track`, `fishid segment`, `fishid monitor` e `fishid export-obis`.
- **Resultados auditáveis de EM:** [`docs/results/em_benchmark_summary.csv`](docs/results/em_benchmark_summary.csv) com as 18 execuções reais em vídeo de convés e tabelas atualizadas em `docs/BENCHMARK.md` e `docs/MODEL_CARD.md`.
- **FinOps & Proteção Anti-Bot (Azure + Cloudflare Free Tier):** desconexão automática por inatividade (5 min), desligamento noturno (22h BRT) + religamento matinal (08h BRT), `robots.txt` + Nginx anti-bot e Cloudflare Worker gratuito na borda.
- **Demo pública no Hugging Face Spaces:** badge no topo dos READMEs apontando para `viniciusjose/fishid-studio`.

### Agradecimentos aos contribuidores
Agradecemos a todos os contribuidores que abriram issues, enviaram PRs, melhorias de testes, logging de `X-Request-ID`, validação de configuração Docker e documentação nesta versão.

## [1.0.0] — 2026-11-22
- Lançamento inicial do FishID Studio com classificador ConvNeXt-Tiny (10 espécies pelágicas), pipeline de Monitoramento Eletrônico (YOLO-World + SAM 2.1 + ByteTrack + biometria curva) e DOI no Zenodo (`10.5281/zenodo.24451918`).
