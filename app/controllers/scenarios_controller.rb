class ScenariosController < ApplicationController
  TEMPERATURE_EXPLORER_RANGE = (0..120).freeze

  def energy_scale
    load_calculator_inputs if params.key?(:it_power_kw)
    render :energy_scale, status: @errors.present? ? 422 : 200
  end

  def index
    load_calculator_inputs
    if @errors.empty?
      @result = @calculator.calculate
      @mission = @mission_calculator.calculate
      @mission_sensitivity = @mission_calculator.sensitivity if @mission[:sized]
      @scales = OrbitalPowerCalculator::PRESETS.map do |label, power|
        [label, @calculator.with(it_power_kw: power).calculate]
      end
      @temperature_results = TEMPERATURE_EXPLORER_RANGE.to_h do |temperature|
        [temperature, @calculator.with(radiator_temperature_c: temperature).calculate]
      end
    end
    render :index, status: @errors.empty? ? 200 : 422
  end

  def debris
    @cascade_scenarios = CascadeEstimate.scenarios
    @cascade_sensitivity = CascadeEstimate.sensitivity(@cascade_scenarios.last)
    @cascade_thresholds = @cascade_scenarios.map { |scenario| CascadeEstimate.thresholds(scenario) }
  end

  def fleet_design
    @fleet_templates = FleetDesign::Scenarios::TEMPLATES
    @fleet_template_key = params[:scenario].presence || @fleet_templates.keys.first
    @fleet_template = @fleet_templates[@fleet_template_key]
    return head :not_found unless @fleet_template

    requested_inputs = FleetDesign::CARRIED_POWER_INPUTS.select { |name| params.key?(name) }.to_h do |name|
      [name, params[name]]
    end
    calculator = OrbitalPowerCalculator.new(requested_inputs)
    @fleet_inputs = calculator.inputs.slice(*requested_inputs.keys).except(*calculator.errors.keys)
    linked_residence = @fleet_template[:kind] == :residence && (params.key?(:source_scenario) || params.key?(:source_case))
    if (@fleet_template[:kind] == :power || linked_residence) && !calculator.valid?
      @fleet_errors = calculator.errors
      return render :fleet_design, status: 422
    end

    if linked_residence
      source_scenario, source_case = params.values_at(:source_scenario, :source_case)
      @fleet_source_case = FleetDesign::Scenarios.power_case(source_scenario, source_case, power_inputs: @fleet_inputs)
      return head :not_found unless @fleet_source_case

      @fleet_source_query = {source_scenario: source_scenario, source_case: source_case}
    end

    @fleet_results = FleetDesign::Scenarios.results(@fleet_template, power_inputs: @fleet_inputs,
      residence_spacecraft: @fleet_source_case&.fetch(:spacecraft))
  end

  private

  def load_calculator_inputs
    definitions = OrbitalPowerCalculator::INPUTS.merge(MissionCalculator::INPUTS)
    @form_values = definitions.to_h do |name, settings|
      [name, params.key?(name) ? params[name] : settings.first]
    end
    @calculator = OrbitalPowerCalculator.new(@form_values)
    @mission_calculator = MissionCalculator.new(physics: @calculator, attributes: @form_values)
    @errors = @calculator.errors.merge(@mission_calculator.errors)
    @all_inputs = @calculator.inputs.merge(@mission_calculator.inputs) if @errors.empty?
  end
end
