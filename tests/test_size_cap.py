"""The size cap (oxjob #1987): figure-heavy arXiv PDFs of 20-150 MB parse; only larger files are refused."""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import grobid  # noqa: E402

MB = 1024 * 1024


def test_figure_heavy_pdfs_are_not_refused():
    assert not grobid.is_file_too_large(b"%PDF-" + b"x" * (25 * MB))
    assert not grobid.is_file_too_large(b"%PDF-" + b"x" * (124 * MB))


def test_files_over_the_cap_are_refused():
    assert grobid.is_file_too_large(b"%PDF-" + b"x" * (151 * MB))
