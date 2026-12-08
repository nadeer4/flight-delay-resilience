# Is It the Airline or the Schedule? What Makes U.S. Flights Late (2025)

**A flight-level econometric study of 600,000 U.S. domestic flights. It separates *how well* airlines operate from *where and when* they choose to fly, and shows that the raw on-time rankings get several airlines wrong.**

`600K flights` · `9 airlines` · `363 airports` · `48,280 airport-day fixed effects` · `4 model stages` · `4 robustness checks` · `R + fixest`

![Airline rankings change once flights are compared like-for-like](images/raw_vs_adjusted.png)

## Headline results

- 🔀 **The rankings flip.** Alaska looks average in the raw data (+0.6 pp vs. Southwest) but is the **second-worst airline** once flights are compared like-for-like (+3.4 pp). Allegiant's gap disappears, and Spirit turns out to be more on time than Southwest.
- 🌆 **Time of day outweighs every airline difference.** An evening departure is **15.7 pp** more likely to arrive late than a morning one. That is more than **twice the gap between the best and the worst airline**.
- ✈️ **The Southwest paradox.** Southwest is the airline most likely to *depart* late, yet four other airlines are more likely than it to *arrive* late. Judging airlines on departures alone gets them wrong.
- 🛬 **Busy arrival hours hurt; busy departure hours don't.** The bottleneck is landing, not taking off, so capacity planning should focus there.

## Why this is hard, and how I handled it

A raw comparison of on-time rates is misleading, because **airlines choose where and when they fly**. An airline with many evening flights out of crowded airports will look worse even if it runs a tight operation. Storms and air-traffic-control programs also hit every airline at an airport on the same day.

So the core of the analysis compares **flights that left the same airport on the same day** (origin × date fixed effects, 48,280 airport-days). It then tests whether each airline holds up differently under pressure, using airline × condition interactions and joint Wald tests. Every result is checked against four alternative specifications.

**Why it matters:** McKinsey's *State of Aviation 2025* finds that airlines with more than 90% of flights on time earn about **twice the return on invested capital** of those below 70%. Meanwhile, U.S. on-time performance has slipped from 81% to 78% since 2016. That finding is at the airline level. This project takes the question down to single flights: *which conditions make a flight late, and which airlines cope best?*

## Key findings in detail

**1. Time of day matters more than anything else.** Delays build up through the day: 9% of 5 am departures arrive late, against 32% at 7 pm. The comparison that settles it is between flights leaving **the same airport on the same day**. Even there, an evening departure is **15.7 percentage points** more likely to arrive late than a morning one. That is more than twice the largest gap between any two airlines.

![Effect of each operating condition](images/operating_conditions.png)

**2. Busy arrival hours hurt; busy departure hours don't.** Landing in the destination's busiest hours adds about **1 pp** (p < 0.001). Leaving in the origin's busiest hours has **no significant effect** once time of day is accounted for (p = 0.64). Departing from the airline's own hub gives no protection either. Each extra **10 minutes of schedule padding** lowers the risk by about **1 pp**.

**3. Raw airline rankings mislead** (chart at the top):

| Airline | Raw gap vs. Southwest | Same airport, same day | What changes |
|---|---|---|---|
| Frontier | +6.1 pp | **+4.6 pp** | Gap shrinks by a quarter |
| JetBlue | +5.0 pp | **+3.0 pp** | Gap shrinks by 40% |
| Allegiant | +2.8 pp | −1.8 pp (n.s.) | Gap disappears |
| Alaska | +0.6 pp | **+3.4 pp** | Looks average, is clearly worse |
| American | +2.9 pp | **+2.2 pp** | The gap is mostly real |
| Delta | −1.9 pp | **−2.6 pp** | Most on time |
| Spirit | −0.1 pp | **−2.1 pp** | Better than its reputation |

**4. Airlines cope very differently under pressure.** Joint Wald tests confirm that airlines differ in how they handle busy hours (χ²(8) = 37.6, p < 0.001) and evenings (χ²(8) = 56.3, p < 0.001):
- **Southwest** has the largest evening penalty (+19.6 pp). **Alaska** (+11.0) and **Delta** (+13.4) have the smallest.
- At busy departure hours, **Alaska's** delay risk rises by 3.4 pp, while **JetBlue's** actually falls by 2.4 pp.
- **American's and Alaska's regional partners** are about 3 pp *more* on time than their own mainline flights.

![Airline resilience](images/airline_resilience.png)

**5. The conclusions are robust.** They hold when the outcome includes cancellations and diversions, when the 5% worst "meltdown" airport-days are removed, and in a logit model. Late *departures* rank airlines very differently: Southwest leaves late more often than any other airline but makes up much of it before arrival. So judging airlines on departures alone would mislead.

### What this means
- **Airlines:** protect the evening. Allow longer turn times, keep spare aircraft and reserve crews for the afternoon and evening, and move schedule padding from early flights to late ones.
- **Airports and regulators:** focus capacity and slot decisions on **peak arrival** hours, not departures.
- **Investors and analysts:** compare airlines at the same airports and times. Raw on-time rankings reward airlines that fly easier schedules.

## The models

The outcome is whether a flight arrived **15+ minutes late**. Every model is a **linear probability model**, so each coefficient reads directly as a change in the probability of arriving late, in percentage points. Standard errors are **clustered by origin airport**, because flights leaving the same airport share the same weather and air-traffic-control problems.

The models build up in stages, and each stage answers a sharper question:

| Model | What it adds | Question it answers | What it found |
|---|---|---|---|
| **1. Raw gaps** | Airline dummies only (Southwest = baseline) | How do the airlines' on-time records compare at face value? | Frontier (+6.1 pp) and JetBlue (+5.0 pp) look worst; Delta looks best |
| **2. Operating conditions** | Time of day, origin and destination congestion, regional partner, hub, schedule padding, distance, day of week, month | Which conditions make a flight late? | Evening departures +15.7 pp; busy arrival hours +1.0 pp; busy departure hours no effect (p = 0.64) |
| **3a. Same airport** | Origin-airport fixed effects (363 airports) | Are airlines worse, or do they fly from harder airports? | Removes permanent airport traits: runways, airspace, climate |
| **3b. Same airport, same day** ⭐ | Origin × date fixed effects (48,280 airport-days) | How do airlines compare on the same day at the same airport? | **Main model.** The rankings change: Alaska +0.6 → +3.4 pp, Allegiant +2.8 → −1.8 pp |
| **4. Resilience** | Airline × busy-hour, airline × evening and airline × regional interactions, on top of 3b | Do some airlines hold up better under pressure? | Airlines differ significantly (Wald χ² = 37.6 and 56.3, both p < 0.001). Southwest has the largest evening penalty |
| **Robustness** | Late departure, any disruption, meltdown days removed, logit | Do the conclusions depend on modelling choices? | Arrival results hold across all four checks |

**Statistical tests used:** chi-squared test of airline differences, cluster-robust t-tests, joint Wald tests on groups of interaction terms, a test of equal regional effects for United and Delta (p = 0.07), and delta-method standard errors for each airline's total effect (main effect + interaction).

**Feature engineering:**
- **Congestion:** an hour counts as busy if the airport schedules more flights in it than in its 75th-percentile hour, counted over the whole year.
- **Hub:** the airline runs 40% or more of the departures at that airport.
- **Regional partner:** the flight is operated by SkyWest, Envoy, Endeavor or another regional on behalf of American, Delta, United or Alaska.
- **Schedule padding:** the scheduled flight time minus the route's median scheduled time.
- No two regressors correlate above 0.41, so multicollinearity is not a concern.

### Limitations
- These are associations, not causal effects. Airlines choose their schedules, and they may add padding to flights they expect to run late.
- Congestion is measured as *typical* busy hours, estimated from a 1-in-13 sample, which probably understates its true effect.
- The data covers one year, and it doesn't show staffing, weather or aircraft rotations directly. Tail-number data across several years would let delays be traced from one flight to the next.

## Project structure

```
├── R/01_sample_and_clean.R        BTS monthly files → 600,000-flight clean sample
├── analysis/
│   ├── flight_delays.Rmd          full analysis: EDA, Models 1–4, robustness
│   ├── flight_delays.md           rendered report with all code, output and charts (read this on GitHub)
│   └── figures/
├── data/flights_2025_sample_clean.csv.gz   599,953 cleaned flights (28 MB)
└── images/                        README charts
```

**→ [Read the full analysis](analysis/flight_delays.md)**

## Run it yourself

R 4.x and these packages are needed:

```r
install.packages(c("sandwich", "lmtest", "fixest", "car", "ggplot2", "scales", "knitr"))
```

Then, from the `analysis/` folder:

```r
knitr::knit("flight_delays.Rmd", "flight_delays.md")   # about 1 minute
```

The cleaned sample is included, so the analysis runs straight away. To rebuild the sample from scratch:
1. Download the 12 monthly files of **Marketing Carrier On-Time Performance (Beginning January 2018)** for 2025 from [BTS TranStats](https://www.transtats.bts.gov/), keeping all 45 fields.
2. Save them in `data/raw/` as `T_ONTIME_MARKETING_2025_<Month>.csv`. The script lists the exact names it expects.
3. Run `Rscript R/01_sample_and_clean.R` from the repository root.

## Data and references

- Bureau of Transportation Statistics (2026). *Marketing Carrier On-Time Performance (Beginning January 2018)*, January–December 2025. U.S. Department of Transportation. Public domain.
- McKinsey & Company (2025). *The State of Aviation 2025*.
