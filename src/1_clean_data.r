# this script cleans data for analysis of SPo2 within the UkRox dataset

#load libraries             
library(tidyverse)
library(gtsummary)
library(readxl)

#load data
data <- read_excel("data/UKRoxData.xlsx")

# run cleaning scripts for additional data
source("src/1_1_plymouth_clean_data.R")
source("src/1_1_clean_data_id14.r")
#clean data
data <- data %>%
    #select only relevant variables
    select( MECROXStudy, IMVStart, UKRoxTime, SpO2Time, SpO2Value, Treatment) %>% 
    filter( !is.na(MECROXStudy), !is.na(SpO2Time), !is.na(SpO2Value)) %>% 
    mutate( SpO2Value = as.numeric(SpO2Value)) 

#append plymouth and ID14 data to the main dataset
data <- bind_rows(data, plymouth_data, id14_data)

#format date/time variables
# source datetimes arrive as character strings in several formats
# depending on which dataset a row came from - e.g. "27/03/2023 04:00",
# "2023-03-27 04:00", or "2023-03-27 04:00:00.000" - so try each format in
# turn, filling in only the rows still unparsed by the previous attempt
parse_datetime_flex <- function(x) {
    formats <- c("%Y-%m-%d %H:%M:%OS", "%Y-%m-%d %H:%M", "%d/%m/%Y %H:%M", "%Y-%m-%d")
    out <- as.POSIXct(rep(NA_character_, length(x)))
    for (fmt in formats) {
        still_missing <- is.na(out)
        out[still_missing] <- as.POSIXct(x[still_missing], format = fmt)
    }
    out
}

data <- data %>%
    mutate(
        SpO2Time = parse_datetime_flex(SpO2Time),
        UKRoxTime = parse_datetime_flex(UKRoxTime),
        IMVStart = parse_datetime_flex(IMVStart)
    )

# remove spot less than 80 
data <- data %>%
    filter(SpO2Value >= 80)

#calculate time since randomisation from entry to the study 
data <- data %>%
    mutate( TimeSinceRandomisation = as.numeric(difftime(SpO2Time, UKRoxTime, units = "hours")))    

#max time since randomisation is 168 hours (7 days) so remove any values above this
data <- data %>%
    group_by(MECROXStudy) %>%
    mutate( Maxtime = max(TimeSinceRandomisation, na.rm = T)) 



#filter if time since randomisation is greater than 120 and < -12 (elibilitycriteria is 12 hours pre-randomisation)
#data <- data %>%
#    filter(TimeSinceRandomisation <= 120 & TimeSinceRandomisation >= -12)

# recode treatment labels
data <- data %>%
    mutate(Treatment = recode(Treatment, "Usual" = "Usual care"))


#### addition of PF ratio data
# UKRoxData_V3.xlsx packs each patient's PF ratio readings into one row as a
# comma-separated string, which is unnested below into one row per reading -
# plymouth_data_pfratio is already in that one-row-per-reading long format, so
# it's bound in afterwards rather than before (binding it in first would drop
# it entirely, since distinct()/PFRatio_pre/PFRatio_post below don't apply to it)
data_pfratio <- read_excel("data/UKRoxData_V3.xlsx") %>%
    #select only relevant variables
    rename(
        PFRatio_pre  = `PFRatio_Between_IMVStartTime_&_UKRoxTime`,
        PFRatio_post = `PFRatio_Between_UKRoxTime_+_5DaysUKRoxTime`
    ) %>%
    filter(!is.na(MECROXStudy)) %>%
    distinct(MECROXStudy, .keep_all = TRUE) %>%
    # combine both PFRatio columns, handling NAs
    mutate(PFRatio = case_when(
        !is.na(PFRatio_pre) & !is.na(PFRatio_post) ~ paste(PFRatio_pre, PFRatio_post, sep = ", "),
        !is.na(PFRatio_pre)  ~ PFRatio_pre,
        !is.na(PFRatio_post) ~ PFRatio_post,
        TRUE ~ NA_character_
    )) %>%
    filter(!is.na(PFRatio)) %>%
    # split comma-separated "(datetime)value" entries into individual rows
    mutate(PFRatio_entries = str_split(PFRatio, ",\\s*")) %>%
    unnest(PFRatio_entries) %>%
    mutate(
        PFRatioTime  = as.POSIXct(str_extract(PFRatio_entries, "(?<=\\().*?(?=\\))"), format = "%d/%m/%Y %H:%M"),
        PFRatioValue = as.numeric(str_extract(PFRatio_entries, "(?<=\\))[0-9.]+"))
    ) %>%
    select(MECROXStudy, UKRoxTime, IMVStart, Treatment, PFRatioTime, PFRatioValue)

#append plymouth and ID14 PF ratio data
data_pfratio <- bind_rows(data_pfratio, plymouth_data_pfratio, id14_data_pfratio)

# recode treatment labels
data_pfratio <- data_pfratio %>%
    mutate(Treatment = recode(Treatment, "Usual" = "Usual care"))

# calculate time since randomisation and apply same window as SpO2 data
data_pfratio <- data_pfratio %>%
    mutate(TimeSinceRandomisation = as.numeric(difftime(PFRatioTime, UKRoxTime, units = "hours")))
    # filter(TimeSinceRandomisation <= 120 & TimeSinceRandomisation >= -12)


#### Adding in FiO2 data to calculate S/F ratio
# UKRoxData_V6_AddedFIO2.xlsx has one FiO2 value per SpO2 reading and already
# includes patient 014, so only plymouth_data_sfratio is appended (not ID14)
data_SF <- read_excel("data/UKRoxData_V6_AddedFIO2.xlsx") %>%
    rename(SpO2Time = `SpO2Time/FIO2 Time`) %>%
    select(MECROXStudy, IMVStart, UKRoxTime, SpO2Time, SpO2Value, FiO2Value, Treatment) %>%
    mutate(
        SpO2Value = as.numeric(SpO2Value),
        # missing FiO2 is recorded as the text "NULL" - becomes NA
        FiO2Value = suppressWarnings(as.numeric(FiO2Value)),
        # match plymouth's character datetimes so the two can be bound
        SpO2Time  = format(SpO2Time, "%Y-%m-%d %H:%M")
    )

#append plymouth data (its FiO2 column is named FIO2Value)
data_SF <- bind_rows(
        data_SF,
        plymouth_data_sfratio %>%
            rename(FiO2Value = FIO2Value) %>%
            select(-SFRatio)
    ) %>%
    filter(!is.na(MECROXStudy), !is.na(SpO2Time), !is.na(SpO2Value), !is.na(FiO2Value))

#format date/time variables
data_SF <- data_SF %>%
    mutate(
        SpO2Time  = parse_datetime_flex(SpO2Time),
        UKRoxTime = parse_datetime_flex(UKRoxTime),
        IMVStart  = parse_datetime_flex(IMVStart)
    )

# remove SpO2 less than 80 (as for SpO2 data) and calculate S/F ratio
data_SF <- data_SF %>%
    filter(SpO2Value >= 80) %>%
    mutate(SFRatio = SpO2Value / (FiO2Value / 100))

# calculate time since randomisation
data_SF <- data_SF %>%
    mutate(TimeSinceRandomisation = as.numeric(difftime(SpO2Time, UKRoxTime, units = "hours")))

# recode treatment labels
data_SF <- data_SF %>%
    mutate(Treatment = recode(Treatment, "Usual" = "Usual care"))

