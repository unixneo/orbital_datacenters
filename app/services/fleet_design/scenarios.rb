class FleetDesign
  module Scenarios
    TARGET_IT_KW = 1_000_000
    SMALL_SPACECRAFT_KW = 250
    ORBIT_ALTITUDE_KM = 600

    TEMPLATES = {
      "spacecraft-size" => {
        title: "Spacecraft size", question: "How does spacecraft size affect the fleet?",
        kind: :power, target_kw: TARGET_IT_KW, altitude_km: ORBIT_ALTITUDE_KM,
        cases: [
          {key: "smaller", label: "Smaller spacecraft", spacecraft_kw: SMALL_SPACECRAFT_KW, beta_degrees: 0}.freeze,
          {key: "larger", label: "Larger spacecraft", spacecraft_kw: 1_000, beta_degrees: 0}.freeze
        ].freeze,
        explanation: "Larger spacecraft can reduce the number of vehicles needed. Rounding to whole spacecraft can give the two fleets different installed capacities. When installed capacity matches, the fleets need the same total solar and radiator area in this model because it has no fixed overhead per spacecraft.",
        limits: "The spacecraft count follows from the chosen IT capacity, rounded up to a whole vehicle. Real fleets also have per-vehicle equipment, spare capacity, and packaging constraints. These can change the total requirements and the impact of losing one spacecraft."
      }.freeze,
      "eclipse" => {
        title: "Eclipse conditions", question: "What does an eclipse cost the same fleet?",
        kind: :power, target_kw: TARGET_IT_KW, altitude_km: ORBIT_ALTITUDE_KM,
        cases: [
          {key: "in-plane", label: "Sun in the orbital plane", spacecraft_kw: SMALL_SPACECRAFT_KW, beta_degrees: 0}.freeze,
          {key: "high-sun", label: "Sun high above the plane", spacecraft_kw: SMALL_SPACECRAFT_KW, beta_degrees: 75}.freeze
        ].freeze,
        explanation: "During an eclipse the spacecraft runs on batteries, and the arrays must recharge them during sunlight. The higher Sun angle in this example clears Earth’s shadow for the orbit shown. A mission’s Sun angle can change over time.",
        limits: "The comparison describes one orbit at each Sun angle. Zero eclipse battery means no energy is needed for an eclipse at that angle. Mission battery sizing also depends on seasonal lighting, contingency reserve, aging, and charge and discharge limits."
      }.freeze,
      "farah" => {
        title: "Farah reference", question: "How much of the difference comes from the number of targets?",
        kind: :cascade, scaled_population: FleetDesign.spacecraft_count(TARGET_IT_KW, SMALL_SPACECRAFT_KW),
        explanation: "The reference column comes directly from the debris page. The smaller population keeps the same failed fraction, target area, encounter speed, and fragment exposure duration. This isolates population size.",
        limits: "Reproducing the reference checks that both pages use the same calculation. A real fleet may have different collision cross-sections, orbital overlap, or fragment residence times. A result near R₀ = 1 is particularly sensitive to these assumptions."
      }.freeze,
      "derelict-residence" => {
        title: "Derelict residence", question: "How does a longer derelict residence time affect the same fleet?",
        kind: :residence, spacecraft: FleetDesign.spacecraft_count(TARGET_IT_KW, SMALL_SPACECRAFT_KW),
        replacement_years: 5, disposal_failure_fraction: 0.01,
        cases: [
          {label: "Shorter derelict residence", derelict_years: 2}.freeze,
          {label: "Longer derelict residence", derelict_years: 20}.freeze
        ].freeze,
        explanation: "If failures arrive at the same rate, derelicts accumulate in proportion to how long they remain. Fragment exposure is held fixed, so this comparison isolates the buildup of failed targets.",
        limits: "Both residence times are illustrative inputs for the same shell. They are not derived from atmospheric drag or spacecraft properties. A fleet that is still growing or actively removing derelicts can have a different failed-target population."
      }.freeze
    }.freeze

    def self.power_case(scenario_key, case_key, power_inputs: {})
      template = TEMPLATES[scenario_key]
      return unless template && template.fetch(:kind) == :power

      entry = template.fetch(:cases).find { |candidate| candidate.fetch(:key) == case_key }
      size_case(template, entry, power_inputs) if entry
    end

    def self.results(template, power_inputs: {}, residence_spacecraft: nil)
      case template.fetch(:kind)
      when :power
        template.fetch(:cases).to_h do |entry|
          [entry.fetch(:label), size_case(template, entry, power_inputs)]
        end
      when :cascade
        reference = CascadeEstimate.scenarios.first
        {
          "Farah’s upper band" => reference,
          "Smaller population" => CascadeEstimate.calculate(**reference.fetch(:inputs).merge(satellites: template.fetch(:scaled_population)))
        }
      when :residence
        reference = CascadeEstimate.scenarios.first.fetch(:inputs)
        spacecraft = residence_spacecraft || template.fetch(:spacecraft)
        failures_per_year = spacecraft.fdiv(template.fetch(:replacement_years)) * template.fetch(:disposal_failure_fraction)
        template.fetch(:cases).to_h do |entry|
          years = entry.fetch(:derelict_years)
          failed = years * failures_per_year
          population = spacecraft + failed
          estimate = CascadeEstimate.calculate(**reference.merge(satellites: population, failed_fraction: failed / population))
          [entry.fetch(:label), estimate.merge(active_spacecraft: spacecraft, derelict_years: years, failures_per_year: failures_per_year)]
        end
      end
    end

    def self.size_case(template, entry, power_inputs)
      FleetDesign.size(
        target_kw: power_inputs.fetch(:it_power_kw) { template.fetch(:target_kw) },
        spacecraft_kw: entry.fetch(:spacecraft_kw),
        altitude_km: template.fetch(:altitude_km),
        beta_degrees: entry.fetch(:beta_degrees),
        power_inputs: power_inputs
      ).merge(case_key: entry.fetch(:key), label: entry.fetch(:label))
    end
    private_class_method :size_case
  end
end
