class ScenariosController < ApplicationController
  def index
    definitions = OrbitalPowerCalculator::INPUTS.merge(MissionCalculator::INPUTS)
    @form_values = definitions.to_h do |name, settings|
      [name, params.key?(name) ? params[name] : settings.first]
    end
    @calculator = OrbitalPowerCalculator.new(@form_values)
    @mission_calculator = MissionCalculator.new(physics: @calculator, attributes: @form_values)
    @errors = @calculator.errors.merge(@mission_calculator.errors)
    if @errors.empty?
      @all_inputs = @calculator.inputs.merge(@mission_calculator.inputs)
      @result = @calculator.calculate
      @mission = @mission_calculator.calculate
      @mission_sensitivity = @mission_calculator.sensitivity if @mission[:sized]
      @scales = OrbitalPowerCalculator::PRESETS.map do |label, power|
        [label, @calculator.with(it_power_kw: power).calculate]
      end
    end
    render :index, status: @errors.empty? ? 200 : 422
  end

  def debris
    @cascade_scenarios = CascadeEstimate.scenarios
    @optimistic_cases = CascadeEstimate.optimistic_cases
    @combined_optimistic_estimate = CascadeEstimate.all_optimistic_extremes
  end
end
