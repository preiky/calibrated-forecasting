# Save a figure with the predicted distributions and the planned contrasts.
plot_forecast <- function(d, probabilities, conditions, contrasts, path) {
  n <- length(d$ids)
  columns <- min(n, 2L)
  rows <- ceiling(n / columns)
  groups <- if (nrow(contrasts)) split(seq_len(nrow(contrasts)),
                                         ceiling(seq_len(nrow(contrasts)) / 8)) else list()
  panels <- matrix(seq_len(rows * columns), nrow = rows, byrow = TRUE)
  if (n < length(panels)) panels[rows, columns] <- 0
  if (length(groups)) {
    panels <- rbind(panels, matrix(rep(n + seq_along(groups), each = columns),
                                  ncol = columns, byrow = TRUE))
  }
  contrast_heights <- vapply(groups, function(group) 130 + 18 * length(group), 0.0)
  grDevices::png(path, width = 1400, height = 320 * rows + sum(contrast_heights) + 65,
                 res = 125, bg = "white")
  on.exit(grDevices::dev.off())
  graphics::layout(panels, heights = c(rep(320, rows), contrast_heights))
  graphics::par(oma = c(0, 0, 2.8, 0), family = "serif")
  ymax <- 100 * max(unlist(probabilities))
  for (i in seq_along(d$ids)) {
    id <- d$ids[i]
    p <- 100 * probabilities[[id]]
    x <- d$ratings[[id]]
    graphics::par(mar = c(4.1, 4.3, 2.5, 1), las = 1)
    graphics::plot(x, p, type = "h", lwd = 2, col = "black", ylim = c(0, ymax * 1.06),
                   xlab = "Rating", ylab = "Predicted responses (%)", bty = "l")
    graphics::abline(v = conditions$mean[i], lty = 2, col = "grey45")
    graphics::title(main = gsub("_", " ", id), line = 1.2, cex.main = 1)
    graphics::mtext(sprintf("Mean = %.2f    SD = %.2f", conditions$mean[i], conditions$sd[i]),
                   side = 3, line = 0.2, cex = 0.83)
  }
  for (group in groups) {
    graphics::par(mar = c(0.2, 1, 0.4, 1))
    graphics::plot.new()
    graphics::plot.window(xlim = c(0, 1), ylim = c(0, 1))
    graphics::text(0.02, .91, "Planned contrasts", adj = 0, font = 2)
    columns_x <- c(.02, .51, .69, .83)
    graphics::text(columns_x, .76, c("Contrast", "Mean difference", "Marginal SD", "Standardized effect"),
                   adj = 0, font = 2, cex = .82)
    graphics::segments(.02, .69, .97, .69, col = "grey45")
    y <- seq(.58, .10, length.out = max(4, length(group)))[seq_along(group)]
    for (i in seq_along(group)) {
      j <- group[i]
      s <- contrasts$standardized_effect[j]
      graphics::text(columns_x, y[i],
        c(substr(gsub("_", " ", contrasts$contrast[j]), 1, 64),
          sprintf("%+.2f", contrasts$forecast[j]), sprintf("%.2f", contrasts$marginal_sd[j]), if (is.na(s)) "Undefined" else sprintf("%+.2f", s)),
        adj = 0, cex = .82)
    }
  }
  graphics::mtext("Calibrated forecast", outer = TRUE, side = 3, line = .9, font = 2, cex = 1.35)
  invisible(path)
}
