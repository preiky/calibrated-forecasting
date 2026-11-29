# Save a figure with the predicted distributions and the planned contrasts.
plot_forecast <- function(d, probabilities, average, conditions, contrasts, path) {
  n <- length(d$ids)
  columns <- if (n == 3L || n >= 6L) 3L else min(n, 2L)
  rows <- ceiling(n / columns)
  groups <- if (nrow(contrasts)) split(seq_len(nrow(contrasts)),
                                         ceiling(seq_len(nrow(contrasts)) / 8)) else list()
  panels <- matrix(seq_len(rows * columns), nrow = rows, byrow = TRUE)
  panels[panels > n] <- 0L
  if (length(groups)) {
    panels <- rbind(panels, matrix(rep(n + seq_along(groups), each = columns),
                                  ncol = columns, byrow = TRUE))
  }
  contrast_heights <- vapply(groups, function(group) 112 + 29 * length(group), 0.0)
  grDevices::png(path, width = 1500, height = 325 * rows + sum(contrast_heights) + 92,
                 res = 125, bg = "white")
  on.exit(grDevices::dev.off())
  graphics::layout(panels, heights = c(rep(325, rows), contrast_heights))
  ink <- "#213041"
  grid <- "#E2E8EF"
  colors <- c("#006D77", "#AD4D0F")
  graphics::par(oma = c(0, 0, 4.2, 0), family = "sans", fg = ink, col = ink,
                col.axis = ink, col.lab = ink, col.main = ink)
  ticks <- pretty(c(0, 100 * max(unlist(probabilities), unlist(average))), n = 4)
  ymax <- max(ticks)
  for (i in seq_along(d$ids)) {
    id <- d$ids[i]
    x <- d$ratings[[id]]
    p <- 100 * probabilities[[id]]
    q <- 100 * average[[id]]
    bar_width <- .30 * min(diff(x))
    xlim <- if (length(x) <= 20L) range(x) + c(-bar_width, bar_width) else range(x)
    graphics::par(mar = c(3.5, 3.9, 3.1, 1.1), las = 1, mgp = c(2.05, .60, 0))
    graphics::plot(x, p, type = "n", xlim = xlim, ylim = c(0, ymax), yaxs = "i",
                   axes = FALSE, xlab = "Rating", ylab = "Predicted responses (%)")
    graphics::abline(h = ticks, col = grid)
    graphics::axis(2, at = ticks, cex.axis = .78, col = grid, col.ticks = grid)
    graphics::axis(1, at = if (length(x) <= 9L) x else axTicks(1),
                   cex.axis = .78, col = grid, col.ticks = grid)
    if (length(x) <= 20L) {
      graphics::rect(x - bar_width, 0, x, p, col = colors[1], border = NA)
      graphics::rect(x, 0, x + bar_width, q, col = colors[2], border = NA)
    } else {
      graphics::lines(x, p, lwd = 2.8, col = colors[1])
      graphics::lines(x, q, lwd = 2.8, lty = 2, col = colors[2])
    }
    graphics::title(main = gsub("_", " ", id), line = 1.6, cex.main = .95)
    graphics::mtext(sprintf("Mean %.2f (SD %.2f)", conditions$mean[i], conditions$sd[i]),
                   side = 3, line = .35, adj = 0, cex = .77, col = colors[1])
    graphics::mtext(sprintf("Mean %.2f (SD %.2f)", conditions$equal_weight_mean[i], conditions$equal_weight_sd[i]),
                   side = 3, line = .35, adj = 1, cex = .77, col = colors[2])
  }
  for (group in groups) {
    graphics::par(mar = c(0.2, 1, 0.4, 1))
    graphics::plot.new()
    graphics::plot.window(xlim = c(0, 1), ylim = c(0, 1))
    graphics::text(.03, .88, "Planned contrasts", adj = 0, font = 2)
    graphics::text(.03, .74, "Difference in rating points (standardized effect)", adj = 0, cex = .8)
    columns_x <- c(.03, .61, .81)
    graphics::text(columns_x, .56, c("Contrast", "Calibrated forecast", "Equal-weight average"),
                   adj = 0, font = 2, cex = .84, col = c(ink, colors))
    graphics::segments(.03, .48, .97, .48, col = grid, lwd = 2)
    y <- seq(.40, .08, length.out = max(3, length(group)))[seq_along(group)]
    for (i in seq_along(group)) {
      j <- group[i]
      standardized <- c(contrasts$standardized_effect[j], contrasts$equal_weight_standardized_effect[j])
      standardized <- ifelse(is.na(standardized), "undefined", sprintf("%+.2f", standardized))
      estimates <- c(contrasts$forecast[j], contrasts$equal_weight_forecast[j])
      graphics::text(columns_x, y[i],
        c(substr(gsub("_", " ", contrasts$contrast[j]), 1, 64),
          sprintf("%+.2f (%s)", estimates, standardized)),
        adj = 0, cex = .84, col = c(ink, colors))
    }
  }
  graphics::mtext("Forecast comparison", outer = TRUE, side = 3, line = 2.2, font = 2, cex = 1.5, col = ink)
  graphics::mtext("Calibrated forecast", outer = TRUE, side = 3, line = .8,
                  adj = .40, col = colors[1], font = 2)
  graphics::mtext("Equal-weight average", outer = TRUE, side = 3, line = .8,
                  adj = .60, col = colors[2], font = 2)
  invisible(path)
}
