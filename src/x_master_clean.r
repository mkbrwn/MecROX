# build a master dataset of every SpO2, FiO2 and PaO2 measurement (with the time
# it was taken) from the Southampton (UK-ROX V6) and Plymouth data
#
# output is long format - one row per measurement:
#   Site, MECROXStudy, UKRoxStudyNo, Treatment, IMVStart, UKRoxTime,
#   Measure (SpO2 / FiO2 / PaO2 / PFRatio / SFRatio), MeasureTime, Value
# units: SpO2 (%), FiO2 (%), PaO2 (kPa), PFRatio (kPa), SFRatio (no units)
#
# saved to data/MecROX_master_data.xlsx (data/ is gitignored - patient-level data)

library(tidyverse)
library(readxl)

# source datetimes come in several text formats - try each in turn
parse_datetime_flex <- function(x) {
    x <- as.character(x)
    formats <- c("%Y-%m-%d %H:%M:%OS", "%Y-%m-%d %H:%M", "%d/%m/%Y %H:%M", "%Y-%m-%d")
    out <- as.POSIXct(rep(NA_character_, length(x)), tz = "UTC")
    for (fmt in formats) {
        still_missing <- is.na(out)
        out[still_missing] <- as.POSIXct(x[still_missing], format = fmt, tz = "UTC")
    }
    out
}

# unpack a comma-separated "(dd/mm/yyyy HH:MM)value, ..." string column into
# one row per reading
unpack_readings <- function(df, col) {
    df %>%
        filter(!is.na(.data[[col]])) %>%
        mutate(entry = str_split(.data[[col]], ",\\s*")) %>%
        unnest(entry) %>%
        transmute(
            MECROXStudy,
            MeasureTime = as.POSIXct(str_extract(entry, "(?<=\\().*?(?=\\))"), format = "%d/%m/%Y %H:%M", tz = "UTC"),
            Value       = as.numeric(str_extract(entry, "(?<=\\))[0-9.]+"))
        )
}


#### Southampton - UKRoxData_V6_AddedFIO2.xlsx (includes patient 014)
v6 <- read_excel("data/UKRoxData_V6_AddedFIO2.xlsx") %>%
    filter(!is.na(MECROXStudy))

# patient-level details
v6_patients <- v6 %>%
    distinct(MECROXStudy, .keep_all = TRUE) %>%
    transmute(
        Site         = "Southampton",
        MECROXStudy,
        UKRoxStudyNo = as.character(UKRoxStudyNo),
        Treatment,
        IMVStart     = parse_datetime_flex(IMVStart),
        UKRoxTime    = parse_datetime_flex(UKRoxTime)
    )

# SpO2 and FiO2 - recorded together, one pair per row
v6_spo2_fio2 <- v6 %>%
    transmute(
        MECROXStudy,
        MeasureTime = parse_datetime_flex(`SpO2Time/FIO2 Time`),
        SpO2        = as.numeric(SpO2Value),
        # missing FiO2 is recorded as the text "NULL"
        FiO2        = suppressWarnings(as.numeric(FiO2Value)),
        # SF ratio = SpO2 (%) / FiO2 (fraction), at the shared SpO2/FiO2 time
        SFRatio     = SpO2 / (FiO2 / 100)
    ) %>%
    pivot_longer(c(SpO2, FiO2, SFRatio), names_to = "Measure", values_to = "Value")

# PaO2 - packed per patient (pre- and post-randomisation columns), at ABG times
v6_pao2 <- bind_rows(
        unpack_readings(distinct(v6, MECROXStudy, .keep_all = TRUE), "PO2_IMVStart_to_UKRox_Date"),
        unpack_readings(distinct(v6, MECROXStudy, .keep_all = TRUE), "PO2_UKRox_to_UKRox+5Days_Date")
    ) %>%
    mutate(Measure = "PaO2")

# PF ratio (kPa) - packed per patient in the same way, at ABG times
v6_pfratio <- bind_rows(
        unpack_readings(distinct(v6, MECROXStudy, .keep_all = TRUE), "PFRatio_Between_IMVStartTime_&_UKRoxTime"),
        unpack_readings(distinct(v6, MECROXStudy, .keep_all = TRUE), "PFRatio_Between_UKRoxTime_+_5DaysUKRoxTime")
    ) %>%
    mutate(Measure = "PFRatio")

southampton <- bind_rows(v6_spo2_fio2, v6_pao2, v6_pfratio) %>%
    left_join(v6_patients, by = "MECROXStudy")


#### Plymouth - MECROX_plymouth_data_cleaned121126.xlsx
# IMV start / UK-ROX enrolment / UK-ROX number are only in the patient summary
plymouth_patients <- read_excel("data/MecRox_Data_Plymouth_reorganised.xlsx", sheet = "Patient Summary") %>%
    transmute(
        Site         = "Plymouth",
        MECROXStudy  = gsub("[^0-9]", "", `MecRox No.`),
        UKRoxStudyNo = as.character(`UK ROX No.`),
        IMVStart     = parse_datetime_flex(`IMV Start`),
        UKRoxTime    = parse_datetime_flex(`UK ROX Enrolled`)
    )

plymouth_hourly <- read_excel("data/MECROX_plymouth_data_cleaned121126.xlsx") %>%
    mutate(
        MECROXStudy = gsub("[^0-9]", "", `MecRox No.`),
        Treatment   = recode(Treatment, "Control" = "Usual", "Intervention" = "Conservative"),
        day         = format(as.Date(`Date (best estimate)`), "%Y-%m-%d"),
        # exact SpO2 reading time when recorded, otherwise the hour of the row
        SpO2Time    = parse_datetime_flex(paste(day, coalesce(`SpO2 reading time`, sprintf("%02d:00", Hour)))),
        # FiO2 and PaO2 both come from the ABG, at the ABG reading time
        ABGTime     = parse_datetime_flex(paste(day, `ABG reading time`))
    )

plymouth <- bind_rows(
        plymouth_hourly %>% transmute(MECROXStudy, Treatment, Measure = "SpO2", MeasureTime = SpO2Time, Value = `SpO2 (%)`),
        plymouth_hourly %>% transmute(MECROXStudy, Treatment, Measure = "FiO2", MeasureTime = ABGTime,  Value = `FiO2 (%)`),
        plymouth_hourly %>% transmute(MECROXStudy, Treatment, Measure = "PaO2", MeasureTime = ABGTime,  Value = `PaO2 (kPa)`),
        # PF ratio (kPa) = PaO2 (kPa) / FiO2 (fraction), matching the UK-ROX units
        plymouth_hourly %>% transmute(MECROXStudy, Treatment, Measure = "PFRatio", MeasureTime = ABGTime, Value = `PaO2 (kPa)` / (`FiO2 (%)` / 100)),
        # SF ratio = SpO2 (%) / FiO2 (fraction) - SpO2 paired with the FiO2 from the
        # ABG on the same hourly row (as in 1_clean_data.r), timed at the SpO2 reading
        plymouth_hourly %>% transmute(MECROXStudy, Treatment, Measure = "SFRatio", MeasureTime = SpO2Time, Value = `SpO2 (%)` / (`FiO2 (%)` / 100))
    ) %>%
    left_join(plymouth_patients, by = "MECROXStudy")


#### combine
master <- bind_rows(southampton, plymouth) %>%
    # exclude ineligible Plymouth patient 101 (as in the analysis pipeline)
    filter(MECROXStudy != "101") %>%
    filter(!is.na(MeasureTime), !is.na(Value)) %>%
    mutate(Treatment = recode(Treatment, "Usual" = "Usual care")) %>%
    distinct() %>%
    select(Site, MECROXStudy, UKRoxStudyNo, Treatment, IMVStart, UKRoxTime, Measure, MeasureTime, Value) %>%
    arrange(Site, MECROXStudy, MeasureTime, Measure)

openxlsx::write.xlsx(master, "data/MecROX_master_data.xlsx", overwrite = TRUE)
