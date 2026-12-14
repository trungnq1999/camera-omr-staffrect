# StaffRect: page geometry and orientation from staff lines for camera-based OMR

Code, benchmark references, true page geometry and per-photograph results for the paper

> Q. T. Nguyen, *StaffRect: Page Geometry and Orientation from Staff Lines for Camera-Based Optical Music Recognition*,
> submitted to the International Journal on Document Analysis and Recognition (IJDAR).

The photographs of the three phones (3 × 192 images) are archived on Zenodo (DOI in the paper).
Backgrounds outside the page are blurred in photographs that showed other documents, and location metadata were removed.

## Contents
| Folder | What |
|---|---|
| `benchmark/prints` | the 32 printed A4 pages (PDF) |
| `benchmark/references_musicxml` | symbol-level reference of every page |
| `benchmark/pages.csv` | page list (piece, composer, source, licence) |
| `benchmark/true_geometry/<phone>.csv` | per photograph: true orientation and paper corners (feature matching against the print) |
| `code/rectify_v22` | **StaffRect** (frozen configuration used in the paper) |
| `code/rectify_v2` | shared modules imported by StaffRect (staff detection, clef templates, up/down cues); not a separate method |
| `code/boundary_rectify` | **Boundary** page-boundary baseline (frozen) |
| `code/baselines` | UVDoc, DocTr and DocGeoNet wrappers, orientation classifiers (Tesseract, docTR), geometric evaluation |
| `code/pipeline`, `code/smt_eval` | engine runner and SER scoring (music21 tokens) |
| `code/tools` | true-geometry diagnosis, oracle pipelines, run scripts |
| `results/per_photograph_ser.csv` | SER of every engine, variant and method for every image (all tables of the paper) |
| `results/summary_stats.json` | SER with page-level bootstrap intervals, paired differences, orientation and per-piece analyses |
| `results/staffrect_geometry` | StaffRect against the true geometry (orientation, homography error) |
| `results/geometry_all_methods` | method-independent geometric evaluation of all methods against the rendered page |
| `results/orientation_classifiers` | Tesseract OSD and docTR decisions on the StaffRect output |
| `results/timing` | run time of the learned baselines |
| `frozen` | SHA-256 hashes and dates of the frozen configurations |

Phones: `ip14pm` iPhone 14 Pro Max, `x12sp` Xiaomi 12S Pro, `sn20` Samsung Galaxy Note 20 5G (test phone).
Conditions: `sang` daylight, `den_ban` desk lamp, `bong` shadow, `nen_roi` cluttered, `nghieng` oblique, `scan_app` phone scanner.
Method names in `per_photograph_ser.csv`: `boundary`, `staffrect`, `staffrect_rotated180`, `oracle_page`, `oracle_orientation+<method>`, `uvdoc`, `doctr`, `docgeonet`.
Some helper documents and folder names are in Vietnamese.

## Reproduce
```bash
python -m venv .venv && . .venv/bin/activate
pip install opencv-python numpy scipy pillow pymupdf music21 pandas
# StaffRect on a folder of photographs; see code/rectify_v22 for the entry point and options
```
Engines (homr, Audiveris, SMT++) are installed separately; see `code/pipeline` and `code/omr_eval/engines.json`.

## Licences
* Code: MIT (see LICENSE).
* References and prints are derived from KernScores and ASAP encodings (CC BY-NC-SA 4.0) and the music21 corpus; they are distributed
  under CC BY-NC-SA 4.0. The musical works are in the public domain.
* Clef templates (`clef_tpl_f.npy`) are cut from renderings of other public-domain pieces.
