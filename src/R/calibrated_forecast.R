# Calibrated forecast. All internal locations and contrasts use the unit scale.
calibration_sd <- function(x) sqrt(mean((x - mean(x))^2))
calibration_mu <- function(p, x) as.vector(p %*% x)
calibration_clip <- function(x, lo, hi) pmin(pmax(x, lo), hi)

calibration_tilt <- function(p, x, goal) {
  logp <- log(.996 * p + .004 / length(x))
  evaluate <- function(theta) {
    logits <- logp + outer(theta, x)
    values <- exp(logits - apply(logits, 1, max))
    values / rowSums(values)
  }
  hi <- rep(32768, nrow(p))
  lo <- -hi
  for (i in seq_len(36)) {
    mid <- (lo + hi) / 2
    below <- calibration_mu(evaluate(mid), x) < goal
    lo[below] <- mid[below]
    hi[!below] <- mid[!below]
  }
  evaluate((lo + hi) / 2)
}

calibration_spread <- function(p, x, mu, desired) {
  delta <- outer(mu, x, function(m, r) r - m)
  for (i in 1:2) {
    variance <- rowSums(p * delta^2)
    z <- delta / sqrt(pmax(variance, .0004))
    quad <- z^2 - 1 - rowSums(p * z^3) * z
    amount <- (desired^2 / pmax(.0004, variance) - 1) / pmax(.20, rowSums(p * quad^2))
    proposal <- p * exp(calibration_clip(calibration_clip(amount, -.4, .4) * quad, -4, 4))
    p <- calibration_tilt(proposal / rowSums(proposal), x, mu)
  }
  p
}

calibration_contrast_labels <- function(C, ids) {
  parts <- regmatches(tolower(ids), gregexpr("[a-z]+|[0-9]+", tolower(ids)))
  words <- sort(unique(unlist(parts)))
  tokens <- lapply(parts, function(x) tabulate(match(x, words), length(words)))
  vapply(seq_len(nrow(C)), function(i) {
    row <- C[i, ]
    if (!identical(sort(unname(row[row != 0])), c(-1, 1))) return(paste0("compound:", i))
    delta <- tokens[[which.max(row)]] - tokens[[which.min(row)]]
    paste(paste(rep(words, pmax(delta, 0)), collapse = "."),
          paste(rep(words, pmax(-delta, 0)), collapse = "."), sep = "/")
  }, "")
}

calibration_model <- function(d) {
  x <- d$x[[1]]
  if (!all(vapply(d$x, function(z) isTRUE(all.equal(as.numeric(z), as.numeric(x))), TRUE)))
    stop("Use one ordered response scale for all conditions of the planned study.")
  C <- d$C
  n <- length(d$ids)
  k <- length(x)
  group <- match(d$groups, unique(d$groups))
  ng <- max(group)
  avg <- function(a) {
    a <- as.matrix(a)
    rowsum(a, group, reorder = FALSE) / tabulate(group, ng)
  }
  group_mu <- function(a) as.vector(avg(a))
  centered <- function(a) a - group_mu(a)[group]
  combine <- function(center, dev) {
    out <- numeric(n)
    for (j in seq_len(ng)) {
      idx <- which(group == j)
      z <- dev[idx] * min(1, .998 / max(diff(range(dev[idx])), 1e-12))
      out[idx] <- calibration_clip(center[j], .001-min(z), .999-max(z)) + z
    }
    out
  }
  # Keep each source as a condition-by-rating matrix.
  B <- lapply(seq_len(8), function(j) do.call(rbind, lapply(d$bank, function(a) a[j, ])))
  cdfs <- lapply(B, function(p) t(apply(p, 1, cumsum)))
  M <- do.call(cbind, lapply(B, calibration_mu, x))
  discrepancy <- function(a,b) mean(calibration_mu(abs(cdfs[[a]]-cdfs[[b]])[, -k, drop=FALSE], diff(x)))
  rel <- (.018 + c(discrepancy(1,2), discrepancy(5,6)))^-2
  g <- rel[1] / sum(rel)
  w <- g*c(.48,.15,.06,.12,.02,.02,.07,.08) + (1-g)*c(.035,.025,.62,.13,.085,.075,.015,.01)
  pop <- .52*B[[1]]+.16*B[[2]]+.22*B[[8]]+.10*B[[7]]
  dec <- .70*B[[3]]+.15*B[[5]]+.15*B[[6]]
  wd <- (1-g)*.72*calibration_clip((calibration_sd(calibration_mu(dec,x))+.035)/(calibration_sd(calibration_mu(pop,x))+.035),.35,1)
  wa <- .04+.16*(1-g)
  base <- (1-wd-wa)*pop+wd*dec+wa*B[[4]]
  odds <- function(v) qlogis(calibration_clip(v,.003,.997))
  evidence <- matrix(0,n,k-1)
  for (j in seq_along(w)) {
    cf <- cdfs[[j]][,-k,drop=FALSE]
    evidence <- evidence + w[j]*sweep(odds(cf),2,odds(colMeans(cf)))
  }
  logits <- sweep(evidence,2,odds(cumsum(colMeans(base))[-k]),"+")
  cdf <- plogis(calibration_clip(logits,-20,20))
  relative <- t(vapply(seq_len(n),function(i) diff(c(0,sort(cdf[i,]),1)),numeric(k)))
  base <- .8*base+.2*relative
  levels <- avg(M)
  mids <- colMeans(levels)
  location <- group_mu(.9*calibration_mu(base,x)+.1*M[,3])
  gap <- group_mu(M[,1]-M[,4])
  role <- g*exp(-((mids[1]-.5)/.20)^2)*calibration_clip(.68*mean(gap)+.32*gap,-.18,.18)
  ranks <- function(values, fun) {
    do.call(cbind,lapply(seq_len(ncol(values)),function(i) rowMeans(fun(outer(values[,i],values[,i],"-")))))
  }
  r <- calibration_mu(ranks(levels,function(z) tanh(z/.035)),w)
  location <- location + .065*calibration_clip((.17-calibration_sd(location))/.13,0,1)*r*abs(r)
  fine <- (k-1)^2/((k-1)^2+12^2)
  aux <- .55*B[[8]]+.45*B[[7]]
  am <- calibration_mu(aux,x)
  pop <- .60*B[[1]]+.15*B[[2]]+.25*B[[8]]
  agree <- exp(-abs(levels[,1]-group_mu(am))/.12)
  location <- location+(.10+.48*fine*(1-g))*agree*(group_mu(calibration_mu(.55*pop+.45*aux,x))-location)
  corroboration <- calibration_clip(sign(mean(gap))*mean(group_mu(am)-levels[,1])/.04,0,1)
  role <- role+g*corroboration*calibration_clip(mean(gap),-.10,.10)*.45
  base <- (.85-.05*fine)*base+(.15+.05*fine)*aux
  mu <- calibration_mu(base,x)
  width <- sqrt(pmax(calibration_mu(base,x^2)-mu^2,0))
  desired <- .43*width+.17*sqrt(pmax(calibration_mu(aux,x^2)-am^2,0))+.40*(.60-.15*fine)*sqrt(mu*(1-mu))
  base <- calibration_spread(base,x,mu,desired)

  # Pool rankings across formats to estimate distances between scenarios.
  coverage <- ng/(ng+3)
  reconstructed <- mean(mids[7:8])
  population <- mean(mids[1:2])
  robust <- median(c(population,reconstructed,mean(mids[3:4])))
  location <- location+coverage*(.15+.65*(1-g))*(robust-mean(location))
  ends <- quantile(calibration_mu(M,w),c(.1,.9),names=FALSE)
  location <- location+.30*calibration_clip(min(.5-ends[1],ends[2]-.5)/.18,0,1)*(.5-mean(location))
  role <- role*(1+.35*calibration_clip(sign(mids[1]-mids[4])*(reconstructed-population)/.04,-1,1))
  signal <- numeric(ng)
  scenario_weight <- 0
  scenario_sd <- calibration_sd(location)
  if (ng>1) {
    rank <- ranks(levels,sign)
    rank <- sweep(rank,2,pmax(.18,apply(rank,2,calibration_sd)),"/")
    noise_g <- mean((rank[,1]-rank[,2])^2)
    noise_d <- mean((rank[,5]-rank[,6])^2)
    blend <- .5*g+.5*(.15+noise_d)/(.30+noise_g+noise_d)
    r <- blend*calibration_mu(rank,c(.48,.14,.02,.10,.015,.015,.11,.12))+
      (1-blend)*calibration_mu(rank,c(.025,.025,.55,.10,.13,.13,.02,.02))
    signal <- r/max(.35,calibration_sd(r))
    scenario_weight <- coverage*(.35+.45*min(1,calibration_sd(r)))
    scenario_sd <- .65*calibration_clip(scenario_sd,.115,.19)+.35*.12
    location <- (1-scenario_weight)*location+scenario_weight*(mean(location)+scenario_sd*signal)
  }

  E <- C %*% M
  vote <- calibration_mu(tanh(E/.017),w)
  gnoise <- abs(E[,1]-E[,2])+.35*abs(E[,1]-E[,8])
  dnoise <- abs(E[,5]-E[,6])+.35*abs(E[,3]-rowMeans(E[,5:6,drop=FALSE]))
  local <- .70*g+.30/(1+((.025+gnoise)/(.025+dnoise))^2)
  raw <- (local*calibration_mu(E,c(.52,.14,.05,.11,.02,.02,.08,.06))+
          (1-local)*calibration_mu(E,c(.02,.02,.70,.12,.065,.055,.01,.01)))*(.78+.22*abs(vote))
  mu <- calibration_mu(base,x)
  variance <- pmax(calibration_mu(base,x^2)-mu^2,0)
  within <- pmax(do.call(cbind,lapply(B,calibration_mu,x^2))-M^2,0)
  pairs <- lapply(seq_len(nrow(C)),function(i) {
    row <- C[i,]
    if (identical(sort(unname(row[row!=0])),c(-1,1))) c(which.max(row),which.min(row)) else integer()
  })
  neighbors <- rep(list(integer()),n)
  for (i in seq_along(pairs)) {
    ab <- pairs[[i]]
    if (!length(ab)) next
    a <- ab[1]
    b <- ab[2]
    neighbors[[a]] <- union(neighbors[[a]],b)
    neighbors[[b]] <- union(neighbors[[b]],a)
    superiority <- vapply(1:8,function(j) sum(B[[j]][a,]*(cdfs[[j]][b,]-.5*B[[j]][b,])),0.0)
    inferred <- qnorm(calibration_clip(superiority,.025,.975))*sqrt(.65*(variance[a]+variance[b])+.35*(within[a,]+within[b,]))
    delta <- M[a,]-M[b,]
    bound <- .045+.45*abs(delta)
    raw[i] <- raw[i]+.45*sum(w*calibration_clip(inferred-delta,-bound,bound))
  }
  aligned <- .45*(g*calibration_tilt(.65*B[[1]]+.35*B[[2]],x,mu)+(1-g)*calibration_tilt(.67*B[[3]]+.33*B[[4]],x,mu))+
    .55*calibration_tilt(.65*B[[8]]+.35*B[[7]],x,mu)
  shape_weight <- calibration_clip(.12+.85*apply(M,1,calibration_sd),.12,.30)
  views <- list(.69*B[[1]]+.31*B[[2]],.78*B[[3]]+.11*(B[[5]]+B[[6]]),B[[4]],.60*B[[8]]+.40*B[[7]])
  qw <- c(.22+.25*g,.40-.20*g,.13,.25-.05*g)
  u <- (seq_len(161)-.5)/161
  consensus <- t(vapply(seq_len(n),function(i) {
    curves <- vapply(views,function(v) x[pmin(k,1L+findInterval(u,cumsum(v[i,]),left.open=TRUE))],numeric(161))
    center <- apply(curves,1,median)
    points <- cummax(calibration_mu(center+calibration_clip(curves-center,-.19,.19),qw))
    put_mass(x,rep(1/161,161),points)
  },numeric(k)))
  shape <- calibration_tilt(consensus,x,mu)

  triangles <- vapply(pairs,function(ab) length(ab)>0 && length(intersect(neighbors[[ab[1]]],neighbors[[ab[2]]]))>0,TRUE)
  labels <- calibration_contrast_labels(C,d$ids)
  pools <- Filter(function(ii) length(ii)>1, split(seq_along(labels),labels))
  inverse <- matrix(0,n,nrow(C))
  if (nrow(C)) {
    s <- svd(C)
    take <- which(s$d>max(s$d)*1e-9)
    inverse <- s$v[,take,drop=FALSE] %*% (t(s$u[,take,drop=FALSE])/s$d[take])
  }
  component <- vapply(seq_len(nrow(C)),function(i) group[which(C[i,]!=0)[1]],1L)
  red <- vapply(seq_len(ng),function(j) {
    idx <- which(component==j & lengths(pairs)==2)
    if (length(idx)) qr(t(C[idx,,drop=FALSE]))$rank/length(idx) else 1
  },0.0)
  relief <- .30*triangles
  shift_rank <- numeric(nrow(C))
  for (ii in pools) {
    groups <- unique(component[ii])
    independence <- length(groups)/length(ii)
    extra <- max(0,length(groups)-2)^2
    relief[ii] <- relief[ii]*independence^2/((1+extra/9)*(1+extra))
    isolated <- Filter(function(i) length(pairs[[i]])==2 && all(lengths(neighbors[pairs[[i]]])==1),ii)
    if (length(isolated)>=3) shift_rank[isolated] <- .035*calibration_mu(ranks(E[isolated,,drop=FALSE],sign),w)
  }
  endpoint <- .38*pmax(0,1-pmin(x,1-x)/.28)

  distribution <- function(role_weight, boost, magnitude) {
    effect <- raw+.013*vote
    for (ii in pools) {
      common <- mean(vote[ii])
      middle <- median(raw[ii])
      confidence <- sqrt(calibration_clip((abs(common)-.23)/.77,0,1))/(1+median(abs(raw[ii]-middle))/(.035+abs(middle)))
      extra <- max(0,magnitude*confidence-middle*sign(common))
      support <- (length(ii)-1)/(length(ii)+2)
      effect[ii] <- effect[ii]+boost*support*((.22+.78*pmax(0,vote[ii]*sign(common)))*sign(common)*extra+
                                               .50*abs(common)*(middle-raw[ii]))
    }
    goal <- combine(location+role_weight*role,centered(calibration_mu(inverse,effect)))
    curve <- calibration_tilt(base,x,goal)
    curve <- (1-shape_weight)*curve+shape_weight*calibration_tilt(aligned,x,calibration_mu(curve,x))
    adapt <- function(p, shift) {
      means <- calibration_mu(p,x)
      combine(group_mu(means),centered(means+calibration_mu(inverse,shift)))
    }
    goal <- adapt(curve,shift_rank-.25*triangles*calibration_mu(C,calibration_mu(curve,x)))
    curve <- .90*calibration_tilt(curve,x,goal)+.10*calibration_tilt(shape,x,goal)
    effects <- calibration_mu(C,calibration_mu(curve,x))
    shift <- relief*effects
    for (ii in pools) {
      common <- mean(vote[ii])
      confidence <- abs(common)
      middle <- median(effects[ii])
      groups <- unique(component[ii])
      support <- (length(groups)/length(ii))^2*mean(red[groups])^2
      repeat_weight <- (length(ii)-1)/(length(ii)+3)
      if (length(ii)==2) repeat_weight <- repeat_weight*calibration_clip((abs(middle)-.12)/.12,0,1)
      shift[ii] <- shift[ii]-.40*(1-confidence)^2*(effects[ii]-middle)+
        .56*repeat_weight*calibration_clip((confidence-.50)/.45,0,1)*sign(common)*max(0,.42*confidence-abs(middle))*support
    }
    goal <- adapt(curve,shift)
    mass <- sweep(curve,2,endpoint,"*")
    rounded <- curve-mass
    rounded[,1] <- rounded[,1]+rowSums(mass[,x<.5,drop=FALSE])
    rounded[,k] <- rounded[,k]+rowSums(mass[,x>=.5,drop=FALSE])
    calibration_tilt(rounded,x,goal)
  }
  list(distribution=distribution, group=group, signal=signal, weight=scenario_weight, sd=scenario_sd)
}

# Deployment settings frozen on the ten development projects. Recipe indices
# in rules.json were zero-based. Recipes 4, 1, 3 receive three extra votes.
calibration_calibrate <- function(d, recipe_weights=c(1,4,1,4,4,1,1,1,1)) {
  x <- d$x[[1]]
  model <- calibration_model(d)
  ensemble <- function(magnitude) {
    p <- matrix(0,length(d$ids),length(x))
    for (i in seq_len(9)) {
      role <- c(.20,.45,.70)[(i-1)%/%3+1]
      boost <- c(.65,1.10,1.55)[(i-1)%%3+1]
      p <- p+recipe_weights[i]*model$distribution(role,boost,magnitude)
    }
    p/sum(recipe_weights)
  }
  ensemble(.30)
}

# The public study format uses one scale. Older file-based inputs can contain
# independent designs on different grids. Run the common rule on each grid.
calibrated_forecast_probabilities <- function(d) {
  grids <- vapply(d$x,function(x) paste(sprintf("%.17g",x),collapse=","),"")
  out <- setNames(vector("list",length(d$ids)),d$ids)
  for (grid in unique(grids)) {
    ids <- d$ids[grids==grid]
    rows <- rowSums(d$C[,ids,drop=FALSE]!=0)>0
    sub <- list(ids=ids,x=d$x[ids],bank=d$bank[ids],C=d$C[rows,ids,drop=FALSE],
                groups=d$groups[ids])
    p <- calibration_calibrate(sub)
    out[ids] <- lapply(seq_along(ids),function(i) as.numeric(p[i,]))
  }
  out
}
