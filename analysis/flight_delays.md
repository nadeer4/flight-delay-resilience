# What makes a U.S. flight late? Operating conditions and airline resilience, 2025



**Question:** which operating conditions most increase the chance that a U.S. domestic flight arrives late, and do some airlines, including the regional partners that fly for them, hold up better than others under those conditions?

**Data:** a reproducible random sample of 50,000 flights from each month of 2025 (600,000 flights). The sample comes from the Bureau of Transportation Statistics on-time data, which covers all 7.7 million domestic flights. `R/01_sample_and_clean.R` draws and cleans the sample.

**Approach:** linear probability models with standard errors clustered by origin airport, built up in stages:

| Model | What it adds | What it answers |
|---|---|---|
| 1 | Airline only | Raw differences between airlines |
| 2 | Operating conditions and controls | Which conditions matter most |
| 3a / **3b** | Origin-airport / **origin × date** fixed effects | Airline performance compared like-for-like (same airport, same day) |
| 4 | Airline × condition interactions, joint Wald tests | Which airlines hold up under pressure |
| Robustness | Other outcomes, extreme days removed, logit | Do the conclusions hold? |


``` r
library(sandwich)   # vcovCL(): standard errors clustered by origin airport
library(lmtest)     # coeftest() and coefci()
library(fixest)     # feols() / feglm(): regressions with many fixed effects
library(car)        # linearHypothesis(): joint Wald tests
library(ggplot2)

theme_set(theme_minimal(base_size = 12) +
          theme(plot.title = element_text(face = "bold"), plot.title.position = "plot",
                panel.grid.minor = element_blank(), legend.position = "top"))
BLUE <- "#2a78d6"; ORANGE <- "#eb6834"; GREY <- "#9a9893"
save_fig <- function(p, name, w = 9, h = 4.6) ggsave(file.path("..", "images", paste0(name, ".png")), p, width = w, height = h, dpi = 200, bg = "white")
pp <- function(x, digits = 1) sprintf(paste0("%+.", digits, "f"), x * 100)   # probability -> signed percentage points
```

## 1. Data and variables


``` r
flights <- read.csv("../data/flights_2025_sample_clean.csv.gz")
cat(format(nrow(flights), big.mark = ","), "flights in the clean sample\n")
```

```
599,953 flights in the clean sample
```

**Model sample.** Only flights that arrived count, because a cancelled or diverted flight can't be "late" or "on time". Hawaiian (HA) is left out: most of its flights are short inter-island hops, and it was merging into Alaska Airlines in 2025. That leaves **9 airlines**. Southwest (WN) is the baseline, because it is the largest airline that flies all of its own flights (no regional partners).


``` r
carriers <- c("WN", "AA", "DL", "UA", "AS", "B6", "F9", "NK", "G4")
airline_names <- c(WN = "Southwest", AA = "American", DL = "Delta", UA = "United", AS = "Alaska",
                   B6 = "JetBlue", F9 = "Frontier", NK = "Spirit", G4 = "Allegiant")

d <- subset(flights, CANCELLED == 0 & DIVERTED == 0 & MKT_UNIQUE_CARRIER %in% carriers)
d$carrier <- factor(d$MKT_UNIQUE_CARRIER, levels = carriers)
cat(format(nrow(d), big.mark = ","), "flights in the model sample;",
    sprintf("%.1f%%", mean(d$ARR_DEL15) * 100), "arrived 15+ minutes late\n")
```

```
582,990 flights in the model sample; 22.2% arrived 15+ minutes late
```

**Variables.**

| Variable | Definition |
|---|---|
| `ARR_DEL15` (outcome) | 1 if the flight arrived 15+ minutes late |
| `time_of_day` | Scheduled departure: morning 6:00–11:59 (baseline), midday 12:00–16:59, evening 17:00–21:59, night 22:00–5:59 |
| `high_cong_origin` / `high_cong_dest` | 1 if the departure (arrival) hour is busier than that airport's 75th-percentile hour over 2025 |
| `regional` | 1 if a regional partner (SkyWest, Envoy, Endeavor…) operates the flight for American, Delta, United or Alaska |
| `hub` | 1 if the airline runs 40%+ of departures at the origin airport |
| `padding` | Scheduled flight time minus the route's median scheduled time (minutes): the schedule buffer |
| Controls | Distance (100s of miles), day of week, month |


``` r
d$dep_hour <- (d$CRS_DEP_TIME %/% 100) %% 24
d$time_of_day <- ifelse(d$dep_hour >= 6 & d$dep_hour < 12, "morning",
                 ifelse(d$dep_hour >= 12 & d$dep_hour < 17, "midday",
                 ifelse(d$dep_hour >= 17 & d$dep_hour < 22, "evening", "night")))
d$time_of_day <- factor(d$time_of_day, levels = c("morning", "midday", "evening", "night"))

d$regional <- as.integer(d$MKT_UNIQUE_CARRIER %in% c("AA", "DL", "UA", "AS") & d$OP_UNIQUE_CARRIER != d$MKT_UNIQUE_CARRIER)
d$distance_100 <- d$DISTANCE / 100
d$day_of_week <- factor(d$DAY_OF_WEEK)
d$month <- factor(d$MONTH)
d$padding <- d$CRS_ELAPSED_TIME - ave(d$CRS_ELAPSED_TIME, d$ORIGIN, d$DEST, FUN = median)

# Congestion and hub describe the airport, so they are counted from ALL sampled flights, including
# cancelled ones (they were still scheduled). Hours are pooled over the year: one day has too few
# sampled flights, but a year has plenty.
flights$dep_hour <- (flights$CRS_DEP_TIME %/% 100) %% 24
dep <- aggregate(list(n = flights$dep_hour), by = flights[c("ORIGIN", "dep_hour")], FUN = length)
dep$high_cong_origin <- as.integer(dep$n > ave(dep$n, dep$ORIGIN, FUN = function(x) quantile(x, 0.75)))
d$high_cong_origin <- dep$high_cong_origin[match(paste(d$ORIGIN, d$dep_hour), paste(dep$ORIGIN, dep$dep_hour))]

flights$arr_hour <- (flights$CRS_ARR_TIME %/% 100) %% 24
d$arr_hour <- (d$CRS_ARR_TIME %/% 100) %% 24
arr <- aggregate(list(n = flights$arr_hour), by = flights[c("DEST", "arr_hour")], FUN = length)
arr$high_cong_dest <- as.integer(arr$n > ave(arr$n, arr$DEST, FUN = function(x) quantile(x, 0.75)))
d$high_cong_dest <- arr$high_cong_dest[match(paste(d$DEST, d$arr_hour), paste(arr$DEST, arr$arr_hour))]

hub_share <- prop.table(table(flights$ORIGIN, flights$MKT_UNIQUE_CARRIER), margin = 1)
d$hub <- as.integer(hub_share[cbind(d$ORIGIN, d$MKT_UNIQUE_CARRIER)] >= 0.40)

d$origin_airport <- factor(d$ORIGIN)
```

Are any of the regressors so closely related that they measure the same thing?


``` r
regressors <- data.frame(high_cong_origin = d$high_cong_origin, high_cong_dest = d$high_cong_dest,
                         midday = as.numeric(d$time_of_day == "midday"), evening = as.numeric(d$time_of_day == "evening"),
                         regional = d$regional, hub = d$hub, distance_100 = d$distance_100, padding = d$padding)
cors <- cor(regressors)
round(cors, 2)
```

```
                 high_cong_origin high_cong_dest midday evening regional   hub distance_100 padding
high_cong_origin             1.00           0.03  -0.18   -0.07     0.05  0.05         0.01    0.07
high_cong_dest               0.03           1.00   0.05    0.02     0.06 -0.03        -0.01    0.04
midday                      -0.18           0.05   1.00   -0.38     0.04  0.00        -0.03   -0.04
evening                     -0.07           0.02  -0.38    1.00    -0.01  0.06        -0.02    0.04
regional                     0.05           0.06   0.04   -0.01     1.00  0.11        -0.41    0.11
hub                          0.05          -0.03   0.00    0.06     0.11  1.00        -0.11   -0.02
distance_100                 0.01          -0.01  -0.03   -0.02    -0.41 -0.11         1.00   -0.02
padding                      0.07           0.04  -0.04    0.04     0.11 -0.02        -0.02    1.00
```

``` r
cat("Largest correlation between two different regressors:", round(max(abs(cors[upper.tri(cors)])), 2), "\n")
```

```
Largest correlation between two different regressors: 0.41 
```

No pair comes close to 0.7, so multicollinearity is not a concern and the variables don't need to be combined (e.g. with PCA).

## 2. Exploratory analysis

### Delays build up through the day


``` r
by_hour <- aggregate(ARR_DEL15 ~ dep_hour, data = d, FUN = mean)
by_hour$n <- as.vector(table(d$dep_hour)[as.character(by_hour$dep_hour)])
by_hour <- subset(by_hour, dep_hour >= 5)   # 0:00-4:59 has very few scheduled departures

p <- ggplot(by_hour, aes(dep_hour, ARR_DEL15)) +
  annotate("rect", xmin = 16.5, xmax = 21.5, ymin = -Inf, ymax = Inf, fill = ORANGE, alpha = 0.10) +
  annotate("text", x = 19, y = 0.035, label = "evening", colour = ORANGE, fontface = "bold") +
  geom_hline(yintercept = mean(d$ARR_DEL15), linetype = "dashed", colour = GREY) +
  geom_line(colour = BLUE, linewidth = 1.1) + geom_point(colour = BLUE, size = 2.2) +
  scale_x_continuous(breaks = seq(5, 23, 2), labels = function(h) sprintf("%02d:00", h)) +
  scale_y_continuous(labels = scales::percent, limits = c(0, NA)) +
  labs(title = "The later a flight is scheduled, the more likely it arrives late",
       subtitle = "Share of flights arriving 15+ minutes late, by scheduled departure hour (dashed = overall average)",
       x = "Scheduled departure hour", y = NULL)
save_fig(p, "late_by_hour", h = 4.2); p
```

![plot of chunk late-by-hour](figures/late-by-hour-1.png)

``` r
by_hour[by_hour$dep_hour %in% c(5, 19), ]
```

```
   dep_hour  ARR_DEL15     n
6         5 0.09057815 16207
20       19 0.31978182 31534
```

### Airlines differ, but they also fly under different conditions


``` r
raw <- aggregate(ARR_DEL15 ~ carrier, data = d, FUN = mean)
raw$airline <- reorder(airline_names[as.character(raw$carrier)], raw$ARR_DEL15)
ggplot(raw, aes(ARR_DEL15, airline)) +
  geom_col(fill = BLUE, width = 0.7) +
  geom_vline(xintercept = mean(d$ARR_DEL15), linetype = "dashed", colour = GREY) +
  geom_text(aes(label = sprintf("%.1f%%", ARR_DEL15 * 100)), hjust = -0.15, size = 3.6) +
  scale_x_continuous(labels = scales::percent, expand = expansion(mult = c(0, 0.12))) +
  labs(title = "Raw late-arrival rate by airline", x = NULL, y = NULL)
```

![plot of chunk raw-by-airline](figures/raw-by-airline-1.png)

``` r
chisq.test(table(d$carrier, d$ARR_DEL15))
```

```

	Pearson's Chi-squared test

data:  table(d$carrier, d$ARR_DEL15)
X-squared = 1422.6, df = 8, p-value < 2.2e-16
```

A raw comparison is unfair if some airlines fly more often from busy airports or in the evening:


``` r
exposure <- rbind("Busy origin hour" = tapply(d$high_cong_origin, d$carrier, mean),
                  "Evening departure" = tapply(d$time_of_day == "evening", d$carrier, mean),
                  "From own hub" = tapply(d$hub, d$carrier, mean),
                  "Operated by a regional" = tapply(d$regional, d$carrier, mean))
colnames(exposure) <- airline_names[colnames(exposure)]
knitr::kable(round(exposure * 100), caption = "% of each airline's flights")
```



Table: % of each airline's flights

|                       | Southwest| American| Delta| United| Alaska| JetBlue| Frontier| Spirit| Allegiant|
|:----------------------|---------:|--------:|-----:|------:|------:|-------:|--------:|------:|---------:|
|Busy origin hour       |        35|       43|    44|     48|     43|      37|       30|     32|        34|
|Evening departure      |        26|       25|    25|     25|     28|      27|       26|     29|        25|
|From own hub           |        48|       60|    47|     57|     49|       4|        1|      1|        38|
|Operated by a regional |         0|       51|    37|     45|     42|       0|        0|      0|         0|

### Congestion is tangled up with time of day

Busy hours tend to be later in the day, so a raw comparison of busy and quiet hours partly measures time of day. Comparing them **within** each period shows a much smaller gap:


``` r
ct <- aggregate(ARR_DEL15 ~ time_of_day + high_cong_origin, data = d, FUN = mean)
ct$congestion <- factor(ct$high_cong_origin, labels = c("Quiet origin hour", "Busy origin hour"))
ggplot(ct, aes(time_of_day, ARR_DEL15, fill = congestion)) +
  geom_col(position = position_dodge(0.75), width = 0.7) +
  scale_fill_manual(values = c("#b8d3f2", BLUE), name = NULL) +
  scale_y_continuous(labels = scales::percent) +
  labs(title = "Within each time of day, busy origin hours add little", x = "Scheduled departure", y = "Late-arrival rate")
```

![plot of chunk congestion-within-time](figures/congestion-within-time-1.png)

## 3. Model 1: raw airline differences

Each airline's late-arrival probability compared with Southwest's, before any adjustment.


``` r
model1 <- lm(ARR_DEL15 ~ carrier, data = d)
vc1 <- vcovCL(model1, cluster = ~ ORIGIN)
coeftest(model1, vcov. = vc1)
```

```

t test of coefficients:

              Estimate Std. Error t value     Pr(>|t|)    
(Intercept)  0.2136538  0.0068923 30.9991    < 2.2e-16 ***
carrierAA    0.0291954  0.0105541  2.7663     0.005670 ** 
carrierDL   -0.0191313  0.0103771 -1.8436     0.065241 .  
carrierUA    0.0039731  0.0082355  0.4824     0.629494    
carrierAS    0.0057093  0.0123389  0.4627     0.643574    
carrierB6    0.0495400  0.0096986  5.1080 0.0000003257 ***
carrierF9    0.0611237  0.0157867  3.8718     0.000108 ***
carrierNK   -0.0013912  0.0108340 -0.1284     0.897826    
carrierG4    0.0275292  0.0131819  2.0884     0.036762 *  
---
Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
```

## 4. Model 2: which operating conditions matter?

A linear probability model: each coefficient is the change in the probability of arriving 15+ minutes late. Standard errors are clustered by origin airport, because flights from the same airport share the same weather and air-traffic-control problems.


``` r
model2 <- lm(ARR_DEL15 ~ carrier + high_cong_origin + high_cong_dest + time_of_day + regional + hub +
               day_of_week + month + distance_100 + padding, data = d)
vc2 <- vcovCL(model2, cluster = ~ ORIGIN)
conditions <- c("time_of_dayevening", "time_of_daymidday", "time_of_daynight", "high_cong_dest",
                "high_cong_origin", "regional", "hub", "padding", "distance_100")
round(cbind(coeftest(model2, vcov. = vc2)[conditions, ], coefci(model2, vcov. = vc2)[conditions, ]), 4)
```

```
                   Estimate Std. Error t value Pr(>|t|)   2.5 %  97.5 %
time_of_dayevening   0.1570     0.0062 25.3976   0.0000  0.1449  0.1691
time_of_daymidday    0.0992     0.0037 27.0286   0.0000  0.0920  0.1063
time_of_daynight     0.0178     0.0093  1.9123   0.0558 -0.0004  0.0360
high_cong_dest       0.0102     0.0020  5.1670   0.0000  0.0063  0.0140
high_cong_origin    -0.0020     0.0042 -0.4739   0.6356 -0.0103  0.0063
regional            -0.0156     0.0072 -2.1585   0.0309 -0.0298 -0.0014
hub                  0.0072     0.0060  1.1900   0.2341 -0.0046  0.0190
padding             -0.0009     0.0002 -4.6525   0.0000 -0.0013 -0.0005
distance_100         0.0001     0.0003  0.2060   0.8368 -0.0005  0.0006
```

``` r
cat("Flights used:", format(nobs(model2), big.mark = ","), "\n")
```

```
Flights used: 582,990 
```

## 5. Model 3: comparing airlines like-for-like

Airlines choose where and when they fly, so their raw delay rates mix how well they operate with where and when they fly. Fixed effects remove the second part:

- **Model 3a: origin-airport fixed effects** remove permanent airport traits such as runways, airspace and climate.
- **Model 3b (main model): origin × date fixed effects** compare flights that **left the same airport on the same day**. That removes the storms, air-traffic-control programs and outages that hit everyone there that day. Day of week and month are absorbed by these fixed effects.


``` r
model3a <- feols(ARR_DEL15 ~ carrier + high_cong_origin + high_cong_dest + time_of_day + regional + hub +
                   day_of_week + month + distance_100 + padding | origin_airport,
                 data = d, vcov = ~ origin_airport)
model3b <- feols(ARR_DEL15 ~ carrier + high_cong_origin + high_cong_dest + time_of_day + regional + hub +
                   distance_100 + padding | origin_airport^FL_DATE,
                 data = d, vcov = ~ origin_airport)
etable(model3a, model3b, keep = c("carrier", "time_of_day", "cong", "regional", "hub", "padding", "distance"),
       digits = 4, fitstat = ~ n + r2)
```

```
                                   model3a             model3b
Dependent Var.:                  ARR_DEL15           ARR_DEL15
                                                              
carrierAA                0.0216** (0.0079)   0.0218** (0.0080)
carrierDL              -0.0276*** (0.0073) -0.0257*** (0.0073)
carrierUA                 -0.0047 (0.0090)    -0.0079 (0.0090)
carrierAS               0.0325*** (0.0090)  0.0339*** (0.0090)
carrierB6                0.0263** (0.0084)  0.0295*** (0.0082)
carrierF9                0.0441** (0.0149)   0.0461** (0.0151)
carrierNK                -0.0216* (0.0098)   -0.0213* (0.0102)
carrierG4                 -0.0090 (0.0114)    -0.0181 (0.0131)
high_cong_origin           0.0012 (0.0040)     0.0027 (0.0043)
high_cong_dest          0.0100*** (0.0018)  0.0090*** (0.0019)
time_of_daymidday       0.1012*** (0.0037)  0.1023*** (0.0039)
time_of_dayevening      0.1567*** (0.0059)  0.1571*** (0.0065)
time_of_daynight         0.0285** (0.0091)   0.0297** (0.0099)
regional                 -0.0160* (0.0071)   -0.0170* (0.0078)
hub                      -0.0102. (0.0058)    -0.0093 (0.0057)
distance_100               0.0004 (0.0003)     0.0003 (0.0003)
padding                -0.0008*** (0.0002) -0.0011*** (0.0002)
Fixed-Effects:         ------------------- -------------------
origin_airport                         Yes                  No
origin_airport-FL_DATE                  No                 Yes
______________________ ___________________ ___________________
S.E.: Clustered         by: origin_airport  by: origin_airport
Observations                       582,990             560,045
R2                                 0.04593             0.19776
---
Signif. codes: 0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
```

### How much of each airline's gap is real?


``` r
carrier_coefs <- function(est, se) data.frame(est = est[paste0("carrier", carriers[-1])], se = se[paste0("carrier", carriers[-1])])
stars <- function(z) ifelse(abs(z) > 3.29, "***", ifelse(abs(z) > 2.58, "**", ifelse(abs(z) > 1.96, "*", ifelse(abs(z) > 1.645, ".", ""))))
fmt <- function(m) paste0(pp(m$est), " ", stars(m$est / m$se))

m1  <- carrier_coefs(coef(model1), sqrt(diag(vc1)))
m2  <- carrier_coefs(coef(model2), sqrt(diag(vc2)))
m3a <- carrier_coefs(coef(model3a), se(model3a))
m3b <- carrier_coefs(coef(model3b), se(model3b))

comparison <- data.frame(Airline = airline_names[carriers[-1]], `Model 1 (raw)` = fmt(m1), `Model 2` = fmt(m2),
                         `Model 3a` = fmt(m3a), `Model 3b (main)` = fmt(m3b), check.names = FALSE, row.names = NULL)
knitr::kable(comparison, align = "lrrrr",
             caption = "Difference in late-arrival probability vs. Southwest, percentage points (*** p<0.001, ** p<0.01, * p<0.05, . p<0.10)")
```



Table: Difference in late-arrival probability vs. Southwest, percentage points (*** p<0.001, ** p<0.01, * p<0.05, . p<0.10)

|Airline   | Model 1 (raw)|  Model 2| Model 3a| Model 3b (main)|
|:---------|-------------:|--------:|--------:|---------------:|
|American  |       +2.9 **| +4.0 ***|  +2.2 **|         +2.2 **|
|Delta     |        -1.9 .|     -0.8| -2.8 ***|        -2.6 ***|
|United    |          +0.4|     +1.4|     -0.5|            -0.8|
|Alaska    |          +0.6|     +1.3| +3.2 ***|        +3.4 ***|
|JetBlue   |      +5.0 ***| +5.5 ***|  +2.6 **|        +3.0 ***|
|Frontier  |      +6.1 ***| +6.9 ***|  +4.4 **|         +4.6 **|
|Spirit    |          -0.1|     +0.2|   -2.2 *|          -2.1 *|
|Allegiant |        +2.8 *|     +1.7|     -0.9|            -1.8|


``` r
gap <- data.frame(airline = airline_names[carriers[-1]], raw = m1$est, adj = m3b$est,
                  lo = m3b$est - 1.96 * m3b$se, hi = m3b$est + 1.96 * m3b$se)
gap$airline <- reorder(gap$airline, gap$adj)
p <- ggplot(gap, aes(y = airline)) +
  geom_vline(xintercept = 0, colour = GREY) +
  geom_segment(aes(x = raw * 100, xend = adj * 100, yend = airline), colour = "#c9c7c1", linewidth = 2.5) +
  geom_errorbarh(aes(xmin = lo * 100, xmax = hi * 100), height = 0.25, colour = BLUE, alpha = 0.6) +
  geom_point(aes(x = raw * 100, colour = "Raw (Model 1)"), size = 3.2) +
  geom_point(aes(x = adj * 100, colour = "Same airport, same day (Model 3b, 95% CI)"), size = 3.6) +
  scale_colour_manual(values = c("Raw (Model 1)" = GREY, "Same airport, same day (Model 3b, 95% CI)" = BLUE), name = NULL) +
  annotate("text", x = 0.1, y = 8.55, label = "Southwest = 0", hjust = 0, vjust = 0, size = 3.3, colour = "#52514e") +
  scale_y_discrete(expand = expansion(add = c(0.6, 1))) +
  labs(title = "Airline rankings change once flights are compared like-for-like",
       subtitle = "Late-arrival probability vs. Southwest, percentage points",
       x = "Percentage points (negative = more on time than Southwest)", y = NULL)
save_fig(p, "raw_vs_adjusted", h = 4.8); p
```

![plot of chunk raw-vs-adjusted](figures/raw-vs-adjusted-1.png)


``` r
labels <- c(time_of_dayevening = "Evening departure (vs morning)", time_of_daymidday = "Midday departure (vs morning)",
            time_of_daynight = "Night departure (vs morning)", high_cong_dest = "Busy arrival hour at destination",
            high_cong_origin = "Busy departure hour at origin", regional = "Operated by a regional partner",
            hub = "Departing from the airline's hub", padding10 = "10 extra minutes of schedule padding")
ct3 <- coeftable(model3b)
cond <- data.frame(term = names(labels),
                   est = c(ct3[names(labels)[-8], 1], ct3["padding", 1] * 10),
                   se  = c(ct3[names(labels)[-8], 2], ct3["padding", 2] * 10))
cond$label <- factor(labels[cond$term], levels = rev(labels))
p <- ggplot(cond, aes(est * 100, label)) +
  geom_vline(xintercept = 0, colour = GREY) +
  geom_errorbarh(aes(xmin = (est - 1.96 * se) * 100, xmax = (est + 1.96 * se) * 100), height = 0.25, colour = BLUE) +
  geom_point(colour = BLUE, size = 3) +
  geom_text(aes(label = sprintf("%+.1f", est * 100)), vjust = -0.9, size = 3.3) +
  labs(title = "Time of day matters far more than anything else",
       subtitle = "Change in the probability of arriving late, percentage points (Model 3b, 95% CI)", x = NULL, y = NULL)
save_fig(p, "operating_conditions", h = 4.2); p
```

![plot of chunk conditions-plot](figures/conditions-plot-1.png)

## 6. Model 4: which airlines hold up under pressure?

The question here is whether busy hours, evening departures and regional operation hurt some airlines more than others. Model 4 keeps Model 3b's fixed effects and adds airline × condition interactions. Each interaction measures how much more (or less) the condition hurts that airline than it hurts Southwest.


``` r
d$midday  <- as.integer(d$time_of_day == "midday")
d$evening <- as.integer(d$time_of_day == "evening")
d$night   <- as.integer(d$time_of_day == "night")

# Only AA, DL, UA and AS have regional flights, so `regional` equals the sum of their four
# carrier:regional terms. The main effect is dropped: each carrier:regional term is that airline's
# own regional effect.
model4d <- feols(ARR_DEL15 ~ carrier + high_cong_origin + high_cong_dest + midday + evening + night + hub +
                   distance_100 + padding + carrier:high_cong_origin + carrier:evening + carrier:regional |
                   origin_airport^FL_DATE, data = d, vcov = ~ origin_airport)
cat("Flights used:", format(nobs(model4d), big.mark = ","),
    "(airport-days where every flight was on time, or every flight late, carry no information and are dropped)\n")
```

```
Flights used: 560,045 (airport-days where every flight was on time, or every flight late, carry no information and are dropped)
```

**Joint Wald tests.**


``` r
cong_terms <- grep(":high_cong_origin", names(coef(model4d)), value = TRUE)
eve_terms  <- grep(":evening", names(coef(model4d)), value = TRUE)
linearHypothesis(model4d, paste(cong_terms, "= 0"))      # H0: no airline differs from Southwest under congestion
```

```

Linear hypothesis test:
carrierAA:high_cong_origin = 0
carrierDL:high_cong_origin = 0
carrierUA:high_cong_origin = 0
carrierAS:high_cong_origin = 0
carrierB6:high_cong_origin = 0
carrierF9:high_cong_origin = 0
carrierNK:high_cong_origin = 0
carrierG4:high_cong_origin = 0

Model 1: restricted model
Model 2: ARR_DEL15 ~ carrier + high_cong_origin + high_cong_dest + midday + 
    evening + night + hub + distance_100 + padding + carrier:high_cong_origin + 
    carrier:evening + carrier:regional | origin_airport^FL_DATE

  Res.Df Df Chisq  Pr(>Chisq)    
1 511737                         
2 511729  8 37.63 0.000008811 ***
---
Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
```

``` r
linearHypothesis(model4d, paste(eve_terms, "= 0"))       # H0: no airline differs from Southwest in the evening
```

```

Linear hypothesis test:
carrierAA:evening = 0
carrierDL:evening = 0
carrierUA:evening = 0
carrierAS:evening = 0
carrierB6:evening = 0
carrierF9:evening = 0
carrierNK:evening = 0
carrierG4:evening = 0

Model 1: restricted model
Model 2: ARR_DEL15 ~ carrier + high_cong_origin + high_cong_dest + midday + 
    evening + night + hub + distance_100 + padding + carrier:high_cong_origin + 
    carrier:evening + carrier:regional | origin_airport^FL_DATE

  Res.Df Df  Chisq     Pr(>Chisq)    
1 511737                             
2 511729  8 56.288 0.000000002479 ***
---
Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
```

``` r
linearHypothesis(model4d, "carrierUA:regional = carrierDL:regional")   # H0: same regional effect for United and Delta
```

```

Linear hypothesis test:
- carrierDL:regional  + carrierUA:regional = 0

Model 1: restricted model
Model 2: ARR_DEL15 ~ carrier + high_cong_origin + high_cong_dest + midday + 
    evening + night + hub + distance_100 + padding + carrier:high_cong_origin + 
    carrier:evening + carrier:regional | origin_airport^FL_DATE

  Res.Df Df  Chisq Pr(>Chisq)  
1 511730                       
2 511729  1 3.1876     0.0742 .
---
Signif. codes:  0 '***' 0.001 '**' 0.01 '*' 0.05 '.' 0.1 ' ' 1
```

**Total effect for each airline** = main effect + that airline's interaction. Its standard error uses the variances of both coefficients and their covariance.


``` r
b <- coef(model4d); V <- vcov(model4d)
total_effect <- function(main) {
  out <- data.frame(carrier = carriers, est = unname(b[main]), se = sqrt(V[main, main]))
  for (i in 2:nrow(out)) {
    int <- paste0("carrier", out$carrier[i], ":", main)
    out$est[i] <- b[main] + b[int]
    out$se[i]  <- sqrt(V[main, main] + V[int, int] + 2 * V[main, int])
  }
  transform(out, airline = airline_names[carrier], lower = est - 1.96 * se, upper = est + 1.96 * se)
}
cong_total <- total_effect("high_cong_origin")
eve_total  <- total_effect("evening")
regional_effect <- data.frame(airline = airline_names[c("AA", "DL", "UA", "AS")],
                              est = b[paste0("carrier", c("AA", "DL", "UA", "AS"), ":regional")],
                              se = sqrt(diag(V)[paste0("carrier", c("AA", "DL", "UA", "AS"), ":regional")]), row.names = NULL)
show_tab <- function(t) transform(t[, c("airline", "est", "lower", "upper")], est = round(est * 100, 1), lower = round(lower * 100, 1), upper = round(upper * 100, 1))
show_tab(cong_total); show_tab(eve_total)
```

```
     airline  est lower upper
WN Southwest -0.8  -2.0   0.3
AA  American -0.4  -1.9   1.2
DL     Delta  0.7  -0.2   1.6
UA    United  1.2  -0.3   2.7
AS    Alaska  3.4   1.6   5.1
B6   JetBlue -2.4  -4.2  -0.6
F9  Frontier -1.2  -3.1   0.7
NK    Spirit  0.1  -2.7   2.9
G4 Allegiant -0.5  -2.6   1.6
```

```
     airline  est lower upper
WN Southwest 19.6  17.8  21.3
AA  American 15.9  14.3  17.6
DL     Delta 13.4  11.5  15.2
UA    United 15.4  14.0  16.9
AS    Alaska 11.0   8.3  13.7
B6   JetBlue 17.7  15.9  19.5
F9  Frontier 14.0  11.6  16.4
NK    Spirit 16.2  14.1  18.2
G4 Allegiant 18.8  15.6  22.1
```

``` r
transform(regional_effect, est = round(est * 100, 1), p = round(2 * pnorm(-abs(est / se)), 3), se = NULL)
```

```
   airline  est     p
1 American -3.2 0.032
2    Delta -1.2 0.137
3   United  0.4 0.457
4   Alaska -3.0 0.019
```


``` r
both <- rbind(transform(cong_total, panel = "Busy departure hour at origin"),
              transform(eve_total, panel = "Evening departure (vs morning)"))
both$airline <- factor(both$airline, levels = rev(airline_names))
both$sig <- ifelse(both$lower > 0 | both$upper < 0, "Different from zero", "Not significant")
p <- ggplot(both, aes(est * 100, airline)) +
  geom_vline(xintercept = 0, colour = GREY) +
  geom_errorbarh(aes(xmin = lower * 100, xmax = upper * 100, colour = sig), height = 0.3) +
  geom_point(aes(colour = sig), size = 2.8) +
  facet_wrap(~ panel, scales = "free_x") +
  scale_colour_manual(values = c("Different from zero" = BLUE, "Not significant" = GREY), name = NULL) +
  labs(title = "Airlines cope very differently with busy hours and evenings",
       subtitle = "Total effect on the probability of arriving late, by airline (percentage points, 95% CI, Model 4)",
       x = "Percentage points", y = NULL) +
  theme(strip.text = element_text(face = "bold", size = 11))
save_fig(p, "airline_resilience", h = 5); p
```

![plot of chunk resilience](figures/resilience-1.png)

## 7. Robustness

Do the main conclusions depend on how "late" is measured or on a few extreme days? Each check below re-runs the main model (3b) with one change:

- **Late departure:** outcome is departing 15+ minutes late (`DEP_DEL15`).
- **Disrupted:** outcome is late, cancelled **or** diverted, using all scheduled flights of the 9 airlines.
- **No meltdown days:** drops the 5% of busy airport-days (20+ sampled flights) with the highest disruption rate.
- **Logit:** a logistic regression with origin-airport fixed effects, in place of the linear model. Its coefficients are converted to approximate average marginal effects (β × mean of p(1 − p)), so they are on the same percentage-point scale.


``` r
spec <- ~ carrier + high_cong_origin + high_cong_dest + time_of_day + regional + hub + distance_100 + padding
rhs <- as.character(spec)[2]

r_dep <- feols(as.formula(paste("DEP_DEL15 ~", rhs, "| origin_airport^FL_DATE")), data = d, vcov = ~ origin_airport)

# All scheduled flights of the 9 airlines, including cancelled and diverted ones
all9 <- subset(flights, MKT_UNIQUE_CARRIER %in% carriers)
all9 <- within(all9, {
  carrier <- factor(MKT_UNIQUE_CARRIER, levels = carriers)
  disrupted <- as.integer(CANCELLED == 1 | DIVERTED == 1 | (!is.na(ARR_DEL15) & ARR_DEL15 == 1))
  time_of_day <- factor(ifelse(dep_hour >= 6 & dep_hour < 12, "morning", ifelse(dep_hour >= 12 & dep_hour < 17, "midday",
                        ifelse(dep_hour >= 17 & dep_hour < 22, "evening", "night"))), levels = levels(d$time_of_day))
  regional <- as.integer(MKT_UNIQUE_CARRIER %in% c("AA", "DL", "UA", "AS") & OP_UNIQUE_CARRIER != MKT_UNIQUE_CARRIER)
  distance_100 <- DISTANCE / 100
  padding <- CRS_ELAPSED_TIME - ave(CRS_ELAPSED_TIME, ORIGIN, DEST, FUN = median)
  high_cong_origin <- dep$high_cong_origin[match(paste(ORIGIN, dep_hour), paste(dep$ORIGIN, dep$dep_hour))]
  high_cong_dest <- arr$high_cong_dest[match(paste(DEST, arr_hour), paste(arr$DEST, arr$arr_hour))]
  hub <- as.integer(hub_share[cbind(ORIGIN, MKT_UNIQUE_CARRIER)] >= 0.40)
  origin_airport <- factor(ORIGIN)
})
r_dis <- feols(as.formula(paste("disrupted ~", rhs, "| origin_airport^FL_DATE")), data = all9, vcov = ~ origin_airport)

# Disruption rate of each airport-day, from all scheduled flights
all9$n <- 1
airport_day <- aggregate(cbind(disrupted, n) ~ ORIGIN + FL_DATE, data = all9, FUN = sum)
airport_day$rate <- airport_day$disrupted / airport_day$n
cutoff <- quantile(airport_day$rate[airport_day$n >= 20], 0.95)
meltdown <- with(subset(airport_day, n >= 20 & rate > cutoff), paste(ORIGIN, FL_DATE))
cat(length(meltdown), "airport-days dropped (disruption rate above", sprintf("%.0f%%", cutoff * 100), ")\n")
```

```
464 airport-days dropped (disruption rate above 57% )
```

``` r
r_calm <- feols(as.formula(paste("ARR_DEL15 ~", rhs, "| origin_airport^FL_DATE")),
                data = subset(d, !paste(ORIGIN, FL_DATE) %in% meltdown), vcov = ~ origin_airport)

r_logit <- feglm(as.formula(paste("ARR_DEL15 ~", rhs, "+ day_of_week + month | origin_airport")),
                 data = d, family = binomial, vcov = ~ origin_airport)
scale_ame <- mean(fitted(r_logit) * (1 - fitted(r_logit)))

terms <- c(paste0("carrier", carriers[-1]), "time_of_dayevening", "high_cong_dest", "high_cong_origin")
term_labels <- c(airline_names[carriers[-1]], "Evening departure", "Busy arrival hour", "Busy departure hour")
cell <- function(est, se) paste0(pp(est), " ", stars(est / se))
robust <- data.frame(
  Term = term_labels,
  `Main (3b)`         = cell(coef(model3b)[terms], se(model3b)[terms]),
  `Late departure`    = cell(coef(r_dep)[terms], se(r_dep)[terms]),
  `Disrupted`         = cell(coef(r_dis)[terms], se(r_dis)[terms]),
  `No meltdown days`  = cell(coef(r_calm)[terms], se(r_calm)[terms]),
  `Logit (AME)`       = cell(coef(r_logit)[terms] * scale_ame, se(r_logit)[terms] * scale_ame),
  check.names = FALSE, row.names = NULL)
knitr::kable(robust, align = "lrrrrr", caption = "Percentage points; airlines are compared with Southwest")
```



Table: Percentage points; airlines are compared with Southwest

|Term                | Main (3b)| Late departure| Disrupted| No meltdown days| Logit (AME)|
|:-------------------|---------:|--------------:|---------:|----------------:|-----------:|
|American            |   +2.2 **|         -2.3 *|  +2.7 ***|          +2.3 **|     +2.2 **|
|Delta               |  -2.6 ***|       -5.7 ***|  -2.5 ***|         -2.6 ***|    -2.9 ***|
|United              |      -0.8|       -6.5 ***|      -0.7|             -0.8|        -0.4|
|Alaska              |  +3.4 ***|         -2.2 *|  +3.7 ***|         +3.5 ***|    +3.4 ***|
|JetBlue             |  +3.0 ***|           -0.3|  +3.2 ***|         +2.9 ***|     +2.4 **|
|Frontier            |   +4.6 **|           -0.6|   +4.9 **|          +4.7 **|     +4.1 **|
|Spirit              |    -2.1 *|       -5.0 ***|    -1.9 .|           -2.1 *|      -2.1 *|
|Allegiant           |      -1.8|       -6.2 ***|      -2.1|             -1.7|        -0.8|
|Evening departure   | +15.7 ***|      +17.8 ***| +16.0 ***|        +15.2 ***|   +15.4 ***|
|Busy arrival hour   |  +0.9 ***|           +0.1|  +0.9 ***|         +0.9 ***|    +1.0 ***|
|Busy departure hour |      +0.3|           -0.3|      +0.3|             +0.3|        +0.1|

**What it shows.** The airline ranking, the evening penalty and the busy-arrival-hour effect barely move when the outcome includes cancellations and diversions, when meltdown days are dropped, or with a logit. Late **departures** tell a different story: every other airline is 0.3–6.5 pp *less* likely than Southwest to leave late, yet American, Alaska, JetBlue and Frontier are all *more* likely than Southwest to arrive late. Southwest leaves late more often but makes up much of the lost time before it arrives, so judging airlines on departures alone would mislead.

## 8. Summary



- **Time of day matters most.** Evening departures are **+15.7 pp** more likely to arrive late than morning ones, even comparing flights from the same airport on the same day. That is more than twice the largest adjusted gap between any two airlines.
- **Busy arrival hours matter, busy departure hours don't.** Arriving in the destination's busiest hours adds **+0.9 pp**. Busy departure hours have no significant effect once time of day is accounted for, and flying from the airline's own hub gives no protection.
- **Raw rankings mislead.** Allegiant's raw gap disappears, JetBlue's and Frontier's shrink by a quarter to 40%, and Alaska goes from average to clearly worse than Southwest. Delta and Spirit are the most on time.
- **Resilience differs by airline.** Southwest has the largest evening penalty and Alaska the smallest. Busy departure hours hurt Alaska (and help JetBlue). American's and Alaska's regional partners are *more* on time than their mainline flights.
- These are **associations, not causal effects**: airlines choose their schedules, and the congestion measure is based on typical busy hours, which likely understates the true effect.
