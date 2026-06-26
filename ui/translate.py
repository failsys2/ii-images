"""Offline RU→EN via ctranslate2 + opus-mt (no torch). ponytail: lazy init."""
from __future__ import annotations

import os
import re
from pathlib import Path

_CYR = re.compile(r"[а-яА-ЯёЁ]")
_MODEL = Path(os.environ.get("TRANSLATE_MODEL", "/app/translate_model"))
_translator = None
_sp_src = None
_sp_tgt = None


def needs_translate(text: str) -> bool:
    return bool(_CYR.search(text))


def _ready() -> bool:
    global _translator, _sp_src, _sp_tgt
    if _translator is not None:
        return True
    if not (_MODEL / "model.bin").is_file():
        return False
    try:
        import ctranslate2
        import sentencepiece as spm

        _translator = ctranslate2.Translator(str(_MODEL), device="cpu", compute_type="int8")
        _sp_src = spm.SentencePieceProcessor(model_file=str(_MODEL / "source.spm"))
        _sp_tgt = spm.SentencePieceProcessor(model_file=str(_MODEL / "target.spm"))
        return True
    except Exception:
        return False


def translate_ru_en(text: str) -> tuple[str, bool]:
    if not needs_translate(text):
        return text, False
    if not _ready():
        return text, False
    try:
        # ponytail: opus-mt language tags required; beam + length cap against loops
        tokens = [">>rus<<", ">>eng<<"] + _sp_src.encode(text.strip(), out_type=str)
        out = _translator.translate_batch(
            [tokens],
            beam_size=2,
            max_decoding_length=min(96, max(24, len(text) * 3)),
            repetition_penalty=1.4,
        )[0]
        hyp = out.hypotheses[0] if out.hypotheses else []
        clean = [t for t in hyp if not t.startswith(">>")]
        result = _sp_tgt.decode(clean).strip()
        result = result.replace("&apos;", "'").replace("  ", " ")
        if len(result) > 180:
            result = result.split(".")[0].split(",")[0].strip()
        return (result or text), bool(result)
    except Exception:
        return text, False
