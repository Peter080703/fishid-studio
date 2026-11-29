"""Command-line interface for FishID Studio (`fishid track`, `fishid monitor`, `fishid export-obis`)."""

from __future__ import annotations

import argparse
import csv
import subprocess
import sys
from pathlib import Path

from fishid import __version__

REPO_ROOT = Path(__file__).resolve().parents[1]


def _run_root_script(script_name: str, extra_args: list[str]) -> int:
    script_path = REPO_ROOT / script_name
    if not script_path.is_file():
        print(f"Erro: script '{script_name}' não encontrado em {REPO_ROOT}.", file=sys.stderr)
        return 1
    cmd = [sys.executable, str(script_path), *extra_args]
    return subprocess.call(cmd)


def _export_obis_command(input_csv: Path, output_csv: Path | None, lat: float | None, lon: float | None, event_date: str | None) -> int:
    backend_dir = str(REPO_ROOT / "backend")
    if backend_dir not in sys.path:
        sys.path.insert(0, backend_dir)
    from darwin_core import export_darwin_core_csv

    if not input_csv.is_file():
        print(f"Erro: arquivo CSV '{input_csv}' não encontrado.", file=sys.stderr)
        return 1

    with input_csv.open("r", encoding="utf-8-sig", newline="") as fh:
        records = list(csv.DictReader(fh))

    dwc_csv = export_darwin_core_csv(
        records,
        default_event_date=event_date,
        decimal_latitude=lat,
        decimal_longitude=lon,
        dataset_name=f"FishID Studio CLI ({input_csv.stem})",
    )

    if output_csv is None:
        sys.stdout.write(dwc_csv)
    else:
        output_csv.parent.mkdir(parents=True, exist_ok=True)
        output_csv.write_text(dwc_csv, encoding="utf-8")
        print(f"Exportado Darwin Core / OBIS ({len(records)} registros) em: {output_csv}")
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="fishid",
        description="FishID Studio CLI — rastreamento de peixes, monitoramento eletrônico (EM) e exportação Darwin Core / OBIS.",
    )
    parser.add_argument("--version", action="version", version=f"fishid {__version__}")

    sub = parser.add_subparsers(dest="command")

    p_track = sub.add_parser("track", help="Rastreia peixes em um vídeo (wrapper para rastrear_peixes_auto.py).")
    p_track.add_argument("video", nargs="?", help="Caminho do vídeo de entrada.")

    p_seg = sub.add_parser("segment", help="Segmenta peixes automaticamente (wrapper para segmentar_peixes_auto.py).")
    p_seg.add_argument("target", nargs="?", help="Caminho da imagem ou vídeo.")

    p_mon = sub.add_parser("monitor", help="Executa monitoramento eletrônico completo (wrapper para monitoramento_em.py).")
    p_mon.add_argument("video", nargs="?", help="Caminho do vídeo de convés.")

    p_obis = sub.add_parser("export-obis", help="Converte um CSV de resumo EM para Darwin Core / OBIS (occurrence.csv).")
    p_obis.add_argument("input_csv", type=Path, help="CSV de entrada (ex.: resumo_peixes.csv).")
    p_obis.add_argument("-o", "--output", type=Path, default=None, help="Caminho do CSV Darwin Core de saída (padrão: stdout).")
    p_obis.add_argument("--lat", type=float, default=None, help="Latitude decimal (WGS84 / EPSG:4326).")
    p_obis.add_argument("--lon", type=float, default=None, help="Longitude decimal (WGS84 / EPSG:4326).")
    p_obis.add_argument("--event-date", type=str, default=None, help="Data/hora ISO-8601 da observação.")

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args, unknown = parser.parse_known_args(argv)

    if args.command == "track":
        extra = ([args.video] if args.video else []) + unknown
        return _run_root_script("rastrear_peixes_auto.py", extra)
    if args.command == "segment":
        extra = ([args.target] if args.target else []) + unknown
        return _run_root_script("segmentar_peixes_auto.py", extra)
    if args.command == "monitor":
        extra = ([args.video] if args.video else []) + unknown
        return _run_root_script("monitoramento_em.py", extra)
    if args.command == "export-obis":
        return _export_obis_command(args.input_csv, args.output, args.lat, args.lon, args.event_date)

    parser.print_help()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
