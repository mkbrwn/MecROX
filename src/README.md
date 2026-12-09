# src/

Analysis scripts. Run from the project root in numerical order — each analysis script calls `source("src/1_clean_data.r")` automatically, which in turn sources the `1_1_*` site scripts.

| Script | Purpose |
|---|---|
| `1_clean_data.r` | Load and clean SpO2 (`data`) and PF ratio (`data_pfratio`) datasets; appends Plymouth and ID14 patients |
| `1_1_plymouth_clean_data.r` | Reshape Plymouth site data to UK-ROX variable names (`plymouth_data`, `plymouth_data_pfratio`); excludes patient 101 |
| `1_1_clean_data_id14.r` | Load UHS patient ID14 (`id14_data`, `id14_data_pfratio`) |
| `2_Spo2_figures.r` | Exploratory SpO2 figures by treatment group |
| `2_1_Spo2_figure_final.r` | Final publication-ready SpO2 figure |
| `2_2_PFRatio_figure.r` | Final publication-ready PF ratio figure with patient counts |
| `3_Spo2_table.r` | Summary tables of SpO2 by 12-hour window and treatment |
| `4_PFRatio_table.r` | Summary tables of PF ratio by 12-hour window and treatment |
