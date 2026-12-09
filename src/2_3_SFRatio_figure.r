# run previous script for cleaning data (provides data_SF)
source("src/1_clean_data.r")
library(patchwork)

# produce a Lowess curve with separate pre- and post-randomisation segments
lowess_split_plot_sfratio <- ggplot(data_SF, aes(x = TimeSinceRandomisation, y = SFRatio)) +
    # single combined linear trend pre-randomisation
    geom_smooth(
        data = data_SF %>% filter(TimeSinceRandomisation < 0),
        aes(colour = "Pre-randomisation"),
        method = "lm", se = TRUE, fill = "grey70"
    ) +
    # separate curves per treatment post-randomisation
    geom_smooth(
        data = data_SF %>% filter(TimeSinceRandomisation >= 0),
        aes(colour = factor(Treatment)),
        method = "loess", se = TRUE, span = 0.75, fill = "grey70"
    ) +
    geom_vline(xintercept = 0, linetype = "dashed", colour = "grey40") +
    scale_colour_manual(
        name = "Treatment group",
        values = c(
            "Pre-randomisation" = "grey40",
            setNames(
                RColorBrewer::brewer.pal(max(3, length(unique(data_SF$Treatment))), "Set1")[seq_len(length(unique(data_SF$Treatment)))],
                levels(factor(data_SF$Treatment))
            )
        )
    ) +
    scale_x_continuous(
        limits = c(-12, 120),
        breaks = c(-12, seq(0, 120, by = 24)),
        expand = expansion(mult = c(0, 0))
    ) +
    labs(
        x = "Time since randomisation (hours)",
        y = expression(SpO[2]~-~FiO[2]~ratio),
    ) +
    theme_bw(base_size = 16) +
    theme(
        legend.position = "inside", legend.position.inside = c(0.85, 0.40), legend.justification = c(1, 1),
        legend.background = element_rect(fill = alpha("white", 0)),
        legend.title = element_text(size = 14),
        legend.text = element_text(size = 12),
        axis.title = element_text(size = 16),
        axis.text = element_text(size = 14),
        panel.border = element_blank(),
        axis.line = element_line(colour = "black"),
        plot.margin = margin(5.5, 20, 5.5, 5.5)
    ) +
    coord_cartesian()

ggsave("output/figures/lowess_sfratio_split.png", plot = lowess_split_plot_sfratio, width = 8, height = 5, dpi = 300)
