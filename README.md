# What Makes a U.S. Flight Late? Operating Conditions and Airline Resilience (2025)

**600,000 domestic flights, 9 airlines, one question: when flights run late, is it the conditions or the airline?**

![Airline rankings change once flights are compared like-for-like](images/raw_vs_adjusted.png)

Reliability is worth real money to an airline. McKinsey's *State of Aviation 2025* reports two things. Airlines with more than 90% of flights on time earn about twice the return on invested capital of airlines below 70%. And U.S. on-time performance has slipped from 81% (2016) to 78% (2024). That is an airline-level finding. It doesn't say **what makes an individual flight late**, or **why some airlines cope better than others**.

I took the question down to the level of single flights. I used a reproducible sample of 600,000 flights from the U.S. Bureau of Transportation Statistics' 2025 on-time data, 50,000 from each month. I then built a series of econometric models that separate *where and when* an airline flies from *how well* it operates.

## Key findings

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

## Methods

| Step | Method |
|---|---|
| Sampling | Reproducible random sample of 50,000 flights from each month of 2025 (`set.seed`) |
| Cleaning | Duplicate removal, date parsing, impossible and extreme records removed (e.g. a 147-mile flight scheduled at 1 minute) |
| Features | Airport congestion (hours above the airport's 75th-percentile hour), hub status (40%+ of departures), regional partner flag, schedule padding against the route median |
| Model 1–2 | Linear probability models, standard errors clustered by origin airport |
| Model 3a / 3b | Origin-airport and **origin × date** fixed effects (48,000+ airport-days), using `fixest` |
| Model 4 | Airline × condition interactions, joint Wald tests, total effects with delta-method standard errors |
| Robustness | Alternative outcomes, meltdown days removed, logit with average marginal effects |

**Why fixed effects?** Airlines choose where and when they fly, so a raw comparison mixes how well an airline operates with how hard its schedule is.
- **Origin-airport fixed effects** remove permanent differences between airports: runways, airspace, climate.
- **Origin × date fixed effects** go further and compare only flights that left the same airport on the same day. That removes storms, air-traffic-control programs and outages that hit every airline there.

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

## About this project

This is a personal project. I built every part of it: the sampling and cleaning, the feature engineering, the four model stages, the robustness checks, the charts and the write-up. I wanted to go beyond the usual "which airline is most on time" ranking and ask a harder question: how much of an airline's delay record comes from its operations, and how much from where and when it chooses to fly?
