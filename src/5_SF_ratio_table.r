# data for SF ratio table

#load libraries             
library(tidyverse)
library(gtsummary)
library(readxl)

source("src/1_1_clean_data_id14.r")

# load SF ratio data for southampton and plymouth
data_sf = read_excel("data/UKRoxData_V6_AddedFIO2.xlsx")

# run previous script for cleaning data (provides data_SF)
source("src/1_clean_data.r")

# summarise SF ratio every 12 hours since randomisation for each MECROXStudy ID
sfratio_12h_summary <- data_SF %>%
    filter(!is.na(TimeSinceRandomisation), !is.na(SFRatio)) %>%
    mutate(TimeWindow = ifelse(
        TimeSinceRandomisation < 0,
        -12,
        floor(TimeSinceRandomisation / 12) * 12
    )) %>%
    group_by(MECROXStudy, TimeWindow) %>%
    summarise(
        n             = n(),
        mean_SFRatio  = mean(SFRatio, na.rm = TRUE),
        .groups = "drop"
    )

# pivot wide so each TimeWindow becomes a column (one row per MECROXStudy)
sfratio_12h_wide <- sfratio_12h_summary %>%
    pivot_wider(
        id_cols     = MECROXStudy,
        names_from  = TimeWindow,
        values_from = c(n, mean_SFRatio),
        names_glue  = "{.value}_h{TimeWindow}"
    ) %>%
    select(-mean_SFRatio_h120)

# produce table for SF ratio values stratified by treatment group (patient-level means)
summary_sfratio <- sfratio_12h_wide %>%
    select(MECROXStudy, starts_with("mean_SFRatio")) %>%
    rename_with(~ gsub("mean_SFRatio_h", "", .x), starts_with("mean_SFRatio")) %>%
    left_join(data_SF %>% distinct(MECROXStudy, Treatment), by = "MECROXStudy") %>%
    select(-MECROXStudy) %>%
    tbl_summary(
        by        = Treatment,
        statistic = list(all_continuous() ~ "{mean} ({sd})"),
        digits    = all_continuous() ~ 2,
        missing   = "no"
    ) %>%
    add_difference(
        test = all_continuous() ~ "t.test",
        estimate_fun = all_continuous() ~ label_style_number(digits = 2)
    ) %>%
    add_n(col_label = "**Patients**") %>%
    modify_header(
        label ~ "**Time Since Randomisation (hours)**",
        estimate ~ "**Mean Difference**"
    )

summary_sfratio %>%
    as_gt() %>%
    gt::gtsave("output/tables/sfratio_12h_by_treatment_patient_level.html")

summary_sfratio %>%
    as_gt() %>%
    gt::gtsave("output/tables/sfratio_12h_by_treatment_patient_level.png")

summary_sfratio %>%
    as_hux_xlsx("output/tables/sfratio_12h_by_treatment_patient_level.xlsx")

# produce table for SF ratio using individual observations (not patient-averaged)
summary_sfratio_obs <- data_SF %>%
    filter(!is.na(TimeSinceRandomisation), !is.na(SFRatio)) %>%
    mutate(TimeWindow = ifelse(
        TimeSinceRandomisation < 0,
        -12,
        floor(TimeSinceRandomisation / 12) * 12
    )) %>%
    filter(TimeWindow < 120) %>%
    ungroup() %>%
    mutate(obs_id = row_number()) %>%
    pivot_wider(
        id_cols     = c(obs_id, Treatment),
        names_from  = TimeWindow,
        values_from = SFRatio,
        names_prefix = "h"
    ) %>%
    select(-obs_id) %>%
    rename_with(~ gsub("^h", "", .x), starts_with("h")) %>%
    tbl_summary(
        by        = Treatment,
        statistic = list(all_continuous() ~ "{mean} ({sd})"),
        digits    = all_continuous() ~ 2,
        missing   = "no"
    ) %>%
    add_difference(
        test = all_continuous() ~ "t.test",
        estimate_fun = all_continuous() ~ label_style_number(digits = 2)
    ) %>%
    add_n(col_label = "**Observations**") %>%
    modify_header(
        label ~ "**Time Since Randomisation (hours)**",
        estimate ~ "**Mean Difference**"
    )

summary_sfratio_obs %>%
    as_gt() %>%
    gt::gtsave("output/tables/sfratio_12h_by_treatment_obs.html")

summary_sfratio_obs %>%
    as_gt() %>%
    gt::gtsave("output/tables/sfratio_12h_by_treatment_obs.png")

summary_sfratio_obs %>%
    as_hux_xlsx("output/tables/sfratio_12h_by_treatment_obs.xlsx")

