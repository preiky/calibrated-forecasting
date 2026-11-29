# Save a figure with the predicted distributions and the planned contrasts.
plot_forecast <- function(d, probabilities, average, conditions, contrasts, path) {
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
  graphics::par(oma = c(0, 0, 3.3, 0), family = "serif")
  colors <- c("#284584", "#007863")
  ymax <- 100 * max(unlist(probabilities), unlist(average))
  for (i in seq_along(d$ids)) {
    id <- d$ids[i]
    p <- 100 * probabilities[[id]]
    x <- d$ratings[[id]]
    graphics::par(mar = c(4.1, 4.3, 2.5, 1), las = 1)
    offset <- .12 * min(diff(x))
    graphics::plot(x - offset, p, type = "h", lwd = 2, col = colors[1],
                   xlim = range(x) + c(-2, 2) * offset, ylim = c(0, ymax * 1.06),
                   xlab = "Rating", ylab = "Predicted responses (%)", bty = "l")
    graphics::segments(x + offset, 0, x + offset, 100 * average[[id]], lwd = 2, col = colors[2])
    graphics::abline(v = conditions$mean[i], lty = 2, col = colors[1])
    graphics::abline(v = conditions$equal_weight_mean[i], lty = 3, col = colors[2])
    graphics::title(main = gsub("_", " ", id), line = 1.2, cex.main = 1)
    graphics::mtext(sprintf("Mean %.2f, SD %.2f", conditions$mean[i], conditions$sd[i]),
                   side = 3, line = 0.2, adj = 0, cex = 0.78, col = colors[1])
    graphics::mtext(sprintf("Mean %.2f, SD %.2f", conditions$equal_weight_mean[i], conditions$equal_weight_sd[i]),
                   side = 3, line = 0.2, adj = 1, cex = 0.78, col = colors[2])
  }
  for (group in groups) {
    graphics::par(mar = c(0.2, 1, 0.4, 1))
    graphics::plot.new()
    graphics::plot.window(xlim = c(0, 1), ylim = c(0, 1))
    graphics::text(0.02, .91, "Planned contrasts: difference in points (standardized effect)", adj = 0, font = 2)
    columns_x <- c(.02, .55, .78)
    graphics::text(columns_x, .76, c("Contrast", "Calibrated forecast", "Equal-weight average"),
                   adj = 0, font = 2, cex = .82, col = c("black", colors))
    graphics::segments(.02, .69, .97, .69, col = "grey45")
    y <- seq(.58, .10, length.out = max(4, length(group)))[seq_along(group)]
    for (i in seq_along(group)) {
      j <- group[i]
      standardized <- c(contrasts$standardized_effect[j], contrasts$equal_weight_standardized_effect[j])
      standardized <- ifelse(is.na(standardized), "undefined", sprintf("%+.2f", standardized))
      estimates <- c(contrasts$forecast[j], contrasts$equal_weight_forecast[j])
      graphics::text(columns_x, y[i],
        c(substr(gsub("_", " ", contrasts$contrast[j]), 1, 64),
          sprintf("%+.2f (%s)", estimates, standardized)),
        adj = 0, cex = .82)
    }
  }
  graphics::mtext("Forecast comparison", outer = TRUE, side = 3, line = 1.6, font = 2, cex = 1.35)
  graphics::mtext("Calibrated forecast (left bars)", outer = TRUE, side = 3, line = .45,
                  adj = .27, col = colors[1], font = 2)
  graphics::mtext("Equal-weight average (right bars)", outer = TRUE, side = 3, line = .45,
                  adj = .73, col = colors[2], font = 2)
  invisible(path)
}
