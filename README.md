# 🛰️ Orbiting Datacenters · v0.2.2

A Rails application for exploring the physics of solar-powered datacenters in space.

Compare a 120 kW AI rack, 1 MW cluster, 1 GW facility, and 1 TW scenario. Adjust solar conversion, pointing, sunlight duty cycle, battery efficiency, radiator temperature, emitting faces, emissivity, and incoming radiation. Includes a temperature explorer, scaling tables, an ISS heat-capacity comparison, engineering mass budgets, replacement and availability modeling, lifecycle economics, launch-price break-even analysis, and linked primary references.

The app also has a separate debris-cascade analysis based on Joseph R. Farah’s companion estimate. See [README_DEBRIS.md](README_DEBRIS.md) for the equations, scenario assumptions, results, and limitations.

The **Fleet Design & Tradeoffs** page is a work in progress. See [README_FLEET.md](README_FLEET.md) for its worked comparisons, assumptions, and limits.

The **Energy Scale** page (`/energy-scale`) is a work in progress. It explains the Kardashev levels and compares the app’s 1 TW scenario with global primary energy use and a fraction of the Sun’s output. **Compare your IT load on the Energy Scale** adds the current calculator load to the chart and provides a return link with the same calculator assumptions. The worked collector example puts Musk’s claims about orbital solar, cooling, and the long-term energy goal in context.

## Run locally

Requires Ruby 3.2.2 and Bundler. The app uses Rails 7.1 and a committed dependency lockfile. No database, seed task, JavaScript build, or external API is needed.

```sh
cd /var/orbiting_datacenters
bundle install
bin/dev
```

Open **http://127.0.0.1:3003**. Use `PORT=3004 bin/dev` for a different port. The root page shows a default result immediately. Forms and all calculation tables work without JavaScript; JavaScript enhances the temperature explorer.

Scenarios use GET parameters and can be bookmarked or shared. `/calculate` also accepts the same parameters. Health check: `/up`.

## Physics and units

The solar reference is **1,361 W/m²** at Earth's orbital distance. The Stefan–Boltzmann constant is **5.670374419 × 10⁻⁸ W m⁻² K⁻⁴**. User input is bounded and must be numeric and finite; invalid requests return HTTP 422 with a correction form.

- Continuous electrical load: `P = IT power × overhead multiplier + heat-pump compressor work`.
- Array power during sunlight: `P_sun = P × [1 + (1 − f)/(f × η_b)]`.
- Active collector area: `A_solar = P_sun / (1361 × η_solar × delivery × cos θ)`.
- Eclipse duration: `orbit period × (1 − f)`; one continuous eclipse per cycle is assumed.
- Charge and discharge efficiencies are each `sqrt(η_b)`, where `η_b` is battery round-trip efficiency.
- Nominal storage: `P × eclipse hours / (sqrt(η_b) × usable depth)` in Wh.
- Charge-input power: `P_charge = P × (1 − f)/(f × η_b)`.
- Sunlight heat: `P + P_charge × (1 − sqrt(η_b))`.
- Eclipse heat: `P / sqrt(η_b)`, or `P` if there is no eclipse.
- Peak radiator load is the larger phase heat load. Orbit-average storage loss is also reported; it is not used to undersize peak radiators.
- Net rejection per physical radiator face: `q = F × εσ(T_radiator⁴ − T_sink⁴) − absorbed flux`, with temperatures in kelvin.
- Emitting area: `A_emit = peak heat / q`. Physical radiator sheet area: `A_sheet = A_emit / exposed faces`.

For `q ≤ 0`, no finite radiator size can cool the load under those assumptions. This is a modeled physical outcome, not an input-validation error. Doubling exposed faces halves sheet area only if both faces have the same unobstructed radiative view.

Default: 120 kW IT, overhead 1.15, solar efficiency 30%, delivery 85%, normal incidence, 100% sunlight, 40°C radiator, emissivity 0.9, 3 K effective sink, no added absorbed heat, one radiating face. This favorable reference gives approximately **397.6 m² collector area** and **281.2 m² radiator sheet area**. All engineering defaults are assumptions, not measured performance of an orbital datacenter. The eclipsed LEO example uses an illustrative 62% sunlight duty cycle and 95-minute period; it is not an orbit propagation result.

A 3 K effective radiative sink does not mean the vacuum itself has a cooling temperature. Add incoming solar/albedo/planetary heat or use a warmer effective sink to explore environmental penalties. Do not count the same incoming radiation in both terms. All main spacecraft electrical load is assumed to become heat. Array conversion and delivery losses are treated separately from the onboard compute radiator; detailed array and converter thermal design is excluded.

Farah’s whiteboard example uses a 120 kW heat load and an ideal two-sided radiator near 300 K. Recalculating gives about 131 m² of physical sheet area. The app’s default rack rejects 138 kW with one emitting face, an emissivity of 0.9, and a surface temperature of 40°C. [Farah’s rack radiator example](https://www.youtube.com/watch?v=S1umCJfbJ0w&t=1692s)

Radiator temperatures are surface temperatures, not GPU junction temperatures. The thermal budget below checks passive transport against assumed hardware ceilings and can include an optional heat pump. The physics baseline excludes thermal transients, battery aging and power limits, detailed radiator conduction/flow limits, a general surface-to-surface view-factor network, communications power beyond chosen overhead, and orbital mechanics. The mission module adds explicit engineering margins, reserve storage, mass, replacement, reliability, and cost assumptions as described below. Area is not deployment footprint or launch mass.



## Chip, coolant, radiator, and heat-pump budget

The new thermal defaults are illustrative assumptions dated 30 November 2026, not NVIDIA specifications or demonstrated space hardware. GPU junction ceiling, coolant inlet ceiling, and radiator surface temperature are distinct inputs. The passive chain is:

- Coolant supply = radiator surface + heat-transfer approach.
- Coolant return = supply + coolant rise across equipment.
- Estimated hottest junction = hot return + assumed junction rise.
- Passive radiator ceiling = `min(coolant inlet ceiling, junction ceiling − junction rise − coolant rise) − approach`.

The junction rise represents a lumped worst-case temperature drop for identical parallel equipment at the selected per-module load. A thermal resistance network is not solved. A radiative area can be finite even when the passive coolant or chip ceilings are exceeded. Those rows are marked **radiative capacity only**, and mission mass/cost estimates are blocked until the transport path meets the selected ceilings or the optional heat pump is enabled.

With active lift, cold coolant supply is held at `min(inlet ceiling, junction ceiling − junction rise − coolant rise)`. Cycle evaporator temperature is supply minus approach; condenser temperature is radiator plus approach. The ideal **cooling** COP is `T_cold/(T_hot − T_cold)` in kelvin. Actual assumed COP is the selected fraction of that bound; compressor work is `base equipment heat/COP`. A heat pump is bypassed wherever passive transport is compatible.

All base equipment heat is lifted; compressor work and battery charge/discharge losses are assumed to reach the hot-side radiator directly. Full electrical load includes compressor work, so arrays, eclipse storage, contingency storage, and peak rejected heat all include it. Heat-pump assembly mass per kW lifted is added to non-compute mass, its structure allowance, launch mass, manufacturing cost, and replacement costs. The original overhead multiplier excludes this separately calculated work. The browser preview and server use the same assumptions; applying the preview updates the complete scenario.

The default 40°C surface corresponds to 45°C coolant supply, 55°C return, and an 80°C junction estimate against a 90°C ceiling. At 63°C with two exposed faces, the ideal radiative baseline is about 106 m² for the original 138 kW load, but the default passive hardware ceilings fail. Allowing the assumed 35%-of-Carnot heat pump adds about 35.25 kW, giving approximately 133 m² of radiator sheets and larger arrays/storage. This is a thermodynamic scenario, not a hardware qualification.

Equipment-loop mass flow is `Q/(specific heat × coolant rise)`. Fluid phase changes, freezing, minimum equipment temperatures, pressure drop, circulation pump curves, refrigerant choice, compressor failure rates, and flight qualification are excluded. The generic module failure hazard is not a detailed component reliability model.

Effective radiator exposure F scales the radiative exchange term only. The blocked fraction is assumed to see surfaces at its own temperature, giving zero net exchange there. Additional absorbed heat stays per full face area and is not multiplied by F. Shade can reduce incoming sunlight while also blocking the view; simply stacking faces does not give each a cold sink. The effective sink and absorbed-flux terms must not count the same incoming radiation twice.

Stefan–Boltzmann temperatures always use kelvin: ideal emission at 90°C versus 30°C increases by about 2.06, not `(90/30)^4 = 81`. The radiator is isothermal in this model. The ideal COP reference is [OpenStax, Carnot cycle and refrigerators](https://openstax.org/books/university-physics-volume-2/pages/4-5-the-carnot-cycle); geometry and transport context comes from [NASA spacecraft thermal control](https://www.nasa.gov/smallsat-institute/sst-soa/thermal-control/).

## Engineering, operations, and lifecycle scenarios

Open **Engineering, operations, and economics assumptions** in the main form. Every numeric default in this module is an **illustrative app assumption dated 30 November 2026**, not measured performance, a launch quote, or a reliability forecast. Input bounds limit exploration; they are not statistical uncertainty ranges. Technical context comes from [NASA spacecraft power systems](https://www.nasa.gov/smallsat-institute/sst-soa/power-subsystems/), [Google’s system-design research](https://research.google/blog/exploring-a-space-based-scalable-ai-infrastructure-system-design/), and [GAO’s engineering and economic assessment](https://www.gao.gov/products/gao-26-109012). These references do not supply the app's assumed price and mass defaults.

The form exposes each assumption and its units. The canonical defaults, limits, and field explanations live in `MissionCalculator::INPUTS`; the page shows all of them. In particular, 3 kg/m² arrays, 5 kg/m² radiator assemblies, 150 Wh/kg battery packs, and USD 2,000/kg launch delivery are hypothetical reference values, not claims about currently available space hardware.

### Engineering mass budget

The selected IT load is the target capacity. Extra powered capacity is added for spares, then rounded up to whole compute modules. All installed capacity is conservatively charged to power and heat. Solar collection is enlarged by `(1 − annual degradation)^(-fleet life)` so the required power remains available at the replacement age. The original array delivery factor should exclude this separately modeled aging loss. Radiator sheet area receives the selected area margin. Nameplate contingency storage is added to scaled eclipse storage using the same discharge efficiency and depth-of-discharge assumptions.

Arrays and radiator sheets use kg/m²; compute uses kg/IT kW; battery mass is total nameplate Wh divided by pack-level Wh/kg. A percentage allowance on their combined mass covers structure, deployment, shielding, and other support. It is not a detailed mechanical design. Launch counts round mass/payload upward **at each deployment**; mass-based prices do not charge whole-vehicle purchases or model payload volume, fairing geometry, assembly logistics, orbital transfer, or deployment delays.

### Operations and available capacity

Each module has a constant independent failure hazard λ and survives to a given age with probability `exp(-λ × age)`. For up to 64 modules, the number of survivors follows a binomial distribution. The model caps the capacity of each possible survivor count at the target, averages by probability, and integrates over time. Above 64 modules it uses `min(1, installed/target × exp(-λ × age))`, a large-fleet approximation that can overestimate service when spare capacity is close to running out. Whole-fleet replacement resets module age. Failed modules remain out of service until replacement. Annual failure probability is `1 − exp(-λ)`.

Other downtime reduces this expected hardware capacity. Utilization is then applied equally to Earth and orbit. Outputs are normalized to **120 kW rack-equivalent hours**, not benchmarked GPU throughput or training-job completion. The availability chart and annual timeline show the expected capacity path and fleet deployments. Correlated failures, communications topology, job-level reliability, launch failures, commissioning, and replacement downtime are not simulated. Successful replacement is instantaneous; users must choose other downtime to cover the interruption they expect.

### Lifecycle cost comparison

Both platforms use the same target capacity, compute price per kW, workload utilization, horizon, and real discount rate. Orbital hardware cost is installed compute kW times compute purchase price plus non-compute mass times its USD/kg manufacturing allowance. Every fleet deployment pays full hardware, delivered launch mass, and the selected deployment-risk allowance. Annual operations are a percentage of initial manufacturing cost. Reserve storage is normally unused, so no recurring reserve discharge/recharge energy is added.

Earth pays its facility and compute capital initially, compute-only refreshes at the chosen interval, continuous design-load electricity (`IT kW × PUE × 8,766 hours/year × tariff`), and a separate annual non-electricity operating allowance. Designed power is charged even when utilization or availability is lower. Prices are constant real USD. Capital is discounted at its actual deployment/refresh time; annual costs and capacity are discounted at each year-end, with a proportional final partial year. No replacement is bought exactly at the horizon endpoint. Both platforms have zero residual value at the endpoint. Taxes, debt schedules, revenue, decommissioning/disposal costs, residual facility value, and performance changes at refresh are excluded.

Costs per utilized rack-hour divide discounted lifecycle cost by discounted utilized capacity. The comparison is about capacity at an assumed common power/performance relationship, not proof of cost per useful AI computation. The launch threshold solves the same cost-per-capacity equation including the deployment-risk markup on launch cost. A negative threshold means the orbital scenario cannot match Earth even with free launch under the remaining selected assumptions.

Three sensitivity cases halve, retain, or double array mass, radiator mass, delivered launch price, and failure hazard together, clamped to input bounds. The table shows the actual changed values. These are chosen sensitivity cases, not confidence intervals or forecasts.

## References

The originating reference is [Joseph Farah’s video on orbital datacenters](https://www.youtube.com/watch?v=S1umCJfbJ0w). The header credits [Dr. Joseph Farah](https://josephfarah.co/), who studied supernovae at LCO and UCSB. His own website and [Berkeley profile](https://astro.berkeley.edu/people/joseph-r-farah) identify him as having completed his PhD. This credits the inspiration; the additional mission and cost assumptions are this app’s own. No endorsement, IPO valuation, or launch forecast is asserted. References checked 30 November 2026:

- [NASA GISS solar irradiance](https://data.giss.nasa.gov/modelforce/solar.irradiance/): approximately 1,361 W/m².
- Kopp & Lean (2011) measured 1,360.8 ± 0.5 W/m² at the 2008 solar minimum, supporting the rounded input. [Study abstract hosted by NASA](https://espo.nasa.gov/node/30086)
- SpaceX describes an ambition to deploy up to 100 GW of orbital compute capacity annually and discloses technical and commercial risks. The app’s 1 TW preset represents a continuous IT load. [SpaceX S-1 filed with the SEC](https://www.sec.gov/Archives/edgar/data/1181412/000162828026039276/spaceexplorationtechnologi.htm)
- [NIST CODATA Stefan–Boltzmann constant](https://physics.nist.gov/cgi-bin/cuu/Value?sigma).
- [NASA spacecraft thermal control](https://www.nasa.gov/smallsat-institute/sst-soa/thermal-control/).
- [NASA STS-116 press kit, ATCS overview](https://www.nasa.gov/wp-content/uploads/2023/05/162182main-sts-116-press-kit.pdf#page=62): 35 kW per EATCS loop, 70 kW total design rejection. This is a heat-capacity comparison, not a direct radiator-area comparison.
- [NVIDIA GB200 NVL72 design](https://developer.nvidia.com/blog/nvidia-contributes-nvidia-gb200-nvl72-designs-to-open-compute-project/): a 120 kW rack cooling reference; the app's electrical input is illustrative.
- [Google Research Project Suncatcher](https://research.google/blog/exploring-a-space-based-scalable-ai-infrastructure-system-design/).
- [Incropera et al. convection coefficient table, Michigan Tech](https://pages.mtu.edu/~fmorriso/cm3120/typical_values_heat_transfer_coefficient.pdf): illustrative convection comparisons use `q = hΔT`, not equipment ratings.

## Tests and live-mode checks

```sh
PARALLEL_WORKERS=1 bin/rails test
bin/rails zeitwerk:check
RAILS_ENV=development RAILS_RELATIVE_URL_ROOT=/orbiting_datacenters ASSUME_SSL=true SECRET_KEY_BASE_DUMMY=1 bin/rails runner test/deployment/mounted_app_check.rb
node --check app/assets/javascripts/explorer.js
node test/javascript/explorer_test.js
```

The Minitest dependency stays on version 5 because Rails 7.1's test runner is incompatible with Minitest 6's runner signature.

The app always runs in Rails development mode, including live hosting and the Docker image, as requested by the owner. Code and templates reload automatically. Detailed error pages and the interactive web console remain disabled. Assets resolve from current source files, even if an old precompiled manifest exists. Docker builds require access to a Docker daemon and the image/package registries.

## Live hosting on www.unix.com

The prepared deployment serves **https://www.unix.com/orbiting_datacenters/**, matching the requested application name, using the existing Apache TLS virtual host and an independent Puma listener on **127.0.0.1:3003**. All forms, presets, CSS, JavaScript, and the favicon stay beneath `/orbiting_datacenters/`; no referer-based asset routing is required. The former `/orbiting/` path redirects to the full application name, preserving query parameters.

Run on the server as root, outside a restricted agent sandbox:

```sh
sudo /var/orbiting_datacenters/bin/deploy-live
```

The installer checks the existing Apache configuration and port availability, runs the tests, creates a private `.env.production` secret if absent, sets `RAILS_ENV=development`, installs and enables `orbiting_datacenters.service`, verifies Rails health, backs up the current vhost, and inserts an isolated proxy include before the Stellar rule. It validates Apache before reloading and restores the previous proxy configuration on configuration-test or reload failure. It then checks the public page, a query-driven scenario, and every page asset. Success prints the live URL and Apache backup location.

The unit uses the existing root-owned Ruby 3.2.2 installation, an explicit runtime PATH, a loopback-only listener, automatic restart, and journal logging. Deployment files:

- `config/deploy/apache.conf`: only `/orbiting_datacenters` and `/orbiting_datacenters/…` are proxied.
- `config/deploy/orbiting_datacenters.service`: persistent Rails process.
- `config/puma.live.rb`: development-mode listener on 127.0.0.1:3003.
- `config/puma.production.rb`: compatibility entrypoint for the original service; loads the same development-mode listener.
- `bin/prepare-apache-config`: idempotent additive vhost update.
- `.env.production`: legacy filename for the generated secret and mount settings; contains `RAILS_ENV=development` and is ignored by Git and Docker.

Check or restart the service:

```sh
sudo systemctl status orbiting_datacenters
sudo journalctl -u orbiting_datacenters -n 50 --no-pager
sudo systemctl restart orbiting_datacenters
```

Changing the running Rails mode requires a one-time service restart. Subsequent helper, controller, service, template, and asset edits reload automatically. Configuration, initializer, and dependency changes still require a restart.

Validate the live development Rack mount, assets, and cross-page scenario links without opening sockets:

```sh
RAILS_ENV=development RAILS_RELATIVE_URL_ROOT=/orbiting_datacenters ASSUME_SSL=true SECRET_KEY_BASE_DUMMY=1 bin/rails runner test/deployment/mounted_app_check.rb
```

Service control and `/etc` changes must run on the host when the agent sandbox blocks those operations.

## Code map

- `app/services/orbital_power_calculator.rb`: bounded inputs, physical constants, energy and area calculations.
- `app/services/cascade_estimate.rb`: the PDF-based cascade reproduction-number estimates and sensitivity cases.
- `app/services/mission_calculator.rb`: mass, spare capacity, aging, reserve batteries, replacement, availability, and discounted lifecycle comparison.
- `app/controllers/scenarios_controller.rb`: safe query handling, physics and mission calculations, and the debris-cascade page.
- `app/views/scenarios/index.html.erb`: power and heat form, results, educational comparisons, sources.
- `app/views/scenarios/debris.html.erb`: cascade estimate, assumptions, sensitivity, and source notes. Details: [README_DEBRIS.md](README_DEBRIS.md).
- `app/assets/stylesheets/application.css`: Stellar Distances-inspired responsive styling.
- `app/assets/javascripts/explorer.js`: displays Rails-calculated temperature previews and applies the slider value to the calculator form.
- `test/services/` and `test/controllers/`: numerical conservation and request regression tests.
