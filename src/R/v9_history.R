# Minimal historical design. Survey responses are aligned by these condition IDs.
history_design <- function(conditions, ratings, contrasts=NULL, weights=NULL, project_id=NULL) {
  if (!is.character(conditions) || !length(conditions) || anyNA(conditions) ||
      any(!nzchar(conditions)) || anyDuplicated(conditions)) stop("Supply unique condition IDs.")
  if (!is.numeric(ratings) || length(ratings)<2 || any(!is.finite(ratings)) ||
      any(diff(ratings)<=0)) stop("List every allowed rating in ascending order.")
  list(conditions=setNames(vector("list",length(conditions)), conditions), ratings=ratings,
       contrasts=contrasts, weights=weights, project_id=project_id)
}

v9_history_design <- function(study) {
  ids <- names(study$conditions)
  history_design(ids,study$ratings)
  weights <- study$weights
  if (is.null(weights)) weights <- rep(1,length(ids))
  if (!is.null(names(weights))) {
    if (!setequal(names(weights),ids) || anyDuplicated(names(weights))) stop("Historical weights must match the condition IDs.")
    weights <- weights[ids]
  }
  if (length(weights)!=length(ids) || any(!is.finite(weights) | weights<=0)) stop("Check historical condition weights.")
  contrasts <- study$contrasts
  if (is.null(contrasts) && length(ids)==2) {
    contrasts <- data.frame(contrast="second_minus_first", condition=ids, coefficient=c(-1,1), weight=1)
  }
  if (!is.null(contrasts) && (!all(c("contrast","condition","coefficient","weight") %in% names(contrasts)) ||
      anyNA(contrasts) || any(!contrasts$condition %in% ids) || anyDuplicated(contrasts[c("contrast","condition")]) ||
      any(!is.finite(contrasts$coefficient)) || any(!is.finite(contrasts$weight) | contrasts$weight<=0))) {
    stop("Check the historical contrast table.")
  }
  labels <- unique(contrasts$contrast)
  C <- matrix(0,length(labels),length(ids),dimnames=list(labels,ids))
  cw <- numeric(length(labels))
  for (i in seq_along(labels)) {
    rows <- contrasts[contrasts$contrast==labels[i] & contrasts$coefficient!=0,,drop=FALSE]
    if (nrow(rows)<2 || abs(sum(rows$coefficient))>1e-10 || length(unique(rows$weight))!=1) stop("Invalid historical contrast.")
    C[i,rows$condition] <- rows$coefficient
    cw[i] <- rows$weight[1]
  }
  ratings <- setNames(rep(list(study$ratings),length(ids)),ids)
  list(ids=ids, ratings=ratings, x=lapply(ratings,function(x) (x-min(x))/diff(range(x))),
       C=C, target_weights=as.numeric(weights), contrast_weights=cw)
}

v9_saved_design <- function(directory) {
  metadata <- file.path(directory,"history_design.rds")
  if (file.exists(metadata)) return(readRDS(metadata))
  plan <- file.path(dirname(dirname(directory)),"study_plan.rds")
  if (file.exists(plan)) return(v9_history_design(readRDS(plan)$target$study))
  # Older combined exports contain scale information in their forecast tables.
  d <- load_design(directory)
  d$bank <- NULL
  d
}

v9_history_summary <- function(d, observed) {
  mu <- vapply(d$ids,function(id) sum(d$x[[id]]*observed[[id]]),0.0)
  effects <- abs(v9_mu(d$C,mu))
  order <- order(effects)
  w <- d$contrast_weights[order]
  typical <- if (length(w)) approx(c(0,cumsum(w)/sum(w)),c(effects[order[1]],effects[order]),
                                   xout=.8, rule=2)$y else NA_real_
  list(x=d$x, probabilities=observed, means=mu, weights=d$target_weights/sum(d$target_weights),
       effect_scale=typical, resolution=lengths(d$x)-1L)
}

v9_template <- function(history,x,goal) {
  projected <- list()
  center <- weight <- numeric()
  for (h in history) for (i in seq_along(h$means)) {
    xx <- h$x[[i]]
    p <- h$probabilities[[i]]
    for (mirror in c(FALSE,TRUE)) {
      j <- length(projected)+1L
      projected[[j]] <- put_mass(x,p,if (mirror) 1-xx else xx)
      center[j] <- if (mirror) 1-h$means[i] else h$means[i]
      resolution <- rep_len(h$resolution,length(h$means))[i]
      weight[j] <- .5*h$weights[i]*exp(-1.5*abs(log(resolution/(length(x)-1))))
    }
  }
  kernel <- sweep(exp(-outer(goal,center,"-")^2/.02),2,weight,"*")
  (kernel/rowSums(kernel)) %*% do.call(rbind,projected)
}

# Deployment settings frozen on the ten development projects. Recipe indices
# in rules.json were zero-based. Recipes 4, 1, 3 receive three extra votes.
v9_calibrate <- function(d, history=list(), recipe_weights=c(1,4,1,4,4,1,1,1,1),
                         history_weights=c(.37867348431399583,.3677610010535945,.2535655146324097)) {
  x <- d$x[[1]]
  model <- v9_model(d)
  ensemble <- function(magnitude) {
    p <- matrix(0,length(d$ids),length(x))
    for (i in seq_len(9)) {
      role <- c(.20,.45,.70)[(i-1)%/%3+1]
      boost <- c(.65,1.10,1.55)[(i-1)%%3+1]
      p <- p+recipe_weights[i]*model$distribution(role,boost,magnitude)
    }
    p/sum(recipe_weights)
  }
  base <- ensemble(.30)
  if (!length(history)) return(base)
  scales <- vapply(history,"[[",0.0,"effect_scale")
  typical <- if (all(is.na(scales))) .30 else mean(scales,na.rm=TRUE)
  adapted <- ensemble(.75*.30+.25*typical)
  mu <- v9_mu(adapted,x)
  group <- model$group
  centers <- as.vector(rowsum(mu,group,reorder=FALSE))/tabulate(group)
  variance <- vapply(history,function(h) sum(h$weights*(h$means-sum(h$weights*h$means))^2),0.0)
  external <- sqrt(max(0,median(variance)-mean((mu-centers[group])^2)))
  adjustment <- .45*model$weight*(v9_clip(external,.05,.21)-model$sd)*model$signal
  for (j in seq_along(centers)) {
    values <- mu[group==j]
    adjustment[j] <- v9_clip(adjustment[j],min(0,.001-min(values)),max(0,.999-max(values)))
  }
  goal <- mu+adjustment[group]
  adjusted <- v9_tilt(adapted,x,goal)
  template <- v9_tilt(v9_template(history,x,goal),x,goal)
  history_weights[1]*base+history_weights[2]*(.82*base+.18*template)+history_weights[3]*(.65*adjusted+.35*template)
}

# The public study format uses one scale. Older file-based inputs can contain
# independent designs on different grids. Run the common rule on each grid.
v9_probabilities <- function(d, history) {
  grids <- vapply(d$x,function(x) paste(sprintf("%.17g",x),collapse=","),"")
  out <- setNames(vector("list",length(d$ids)),d$ids)
  for (grid in unique(grids)) {
    ids <- d$ids[grids==grid]
    rows <- rowSums(d$C[,ids,drop=FALSE]!=0)>0
    sub <- list(ids=ids,x=d$x[ids],bank=d$bank[ids],C=d$C[rows,ids,drop=FALSE],
                groups=d$groups[ids])
    p <- v9_calibrate(sub,history)
    out[ids] <- lapply(seq_along(ids),function(i) as.numeric(p[i,]))
  }
  out
}
