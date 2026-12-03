module ApplicationHelper
  APP_VERSION = "0.2.1"

  def metric(value, unit, precision: 1)
    return "No finite size" if value.nil?
    number = if value.abs >= 1_000_000_000
      "#{number_with_precision(value / 1e9, precision: precision, strip_insignificant_zeros: true)} billion"
    elsif value.abs >= 1_000_000
      "#{number_with_precision(value / 1e6, precision: precision, strip_insignificant_zeros: true)} million"
    elsif value.positive? && value < 0.1
      "%.2g" % value
    else
      number_with_precision(value, precision: precision, delimiter: ",", strip_insignificant_zeros: true)
    end
    "#{number} #{unit}"
  end

  def area(value)
    return "No finite size" if value.nil?
    value >= 1e6 ? metric(value / 1e6, "km²", precision: 2) : metric(value, "m²")
  end

  def square_dimensions(area_m2)
    side_m = Math.sqrt(area_m2)
    side = if side_m >= 1000
      metric(side_m / 1000, "km", precision: side_m >= 10_000 ? 1 : 2)
    else
      metric(side_m, "m", precision: 0)
    end
    "#{side} × #{side}"
  end

  def power(value)
    if value >= 1e12
      metric(value / 1e12, "TW", precision: 2)
    elsif value >= 1e9
      metric(value / 1e9, "GW", precision: 2)
    elsif value >= 1e6
      metric(value / 1e6, "MW", precision: 2)
    else
      metric(value / 1000, "kW", precision: 2)
    end
  end

  def model_field(name, hint: nil)
    definition = OrbitalPowerCalculator::INPUTS.merge(MissionCalculator::INPUTS).fetch(name)
    hint ||= definition[4]
    value = @form_values[name]
    value = "" unless value.is_a?(String) || value.is_a?(Numeric)
    content_tag(:div, class: "form-group") do
      label_tag(name, definition.last) +
        number_field_tag(name, value, min: definition[1], max: definition[2], step: :any, required: true,
          aria: { invalid: @errors.key?(name), describedby: hint ? "#{name}_hint" : nil }) +
        (hint ? content_tag(:p, hint, id: "#{name}_hint", class: "hint") : "".html_safe)
    end
  end

  def preset_path(overrides)
    root_path(@all_inputs ? @all_inputs.merge(overrides) : overrides)
  end

  def money(value, precision: 2)
    "$#{metric(value, 'USD', precision: precision)}"
  end

  def mass(value)
    value >= 1000 ? metric(value / 1000, "tonnes", precision: 2) : metric(value, "kg")
  end

  def percent(value)
    metric(value * 100, "%", precision: 1)
  end

  def flux_curve_points
    (0..120).step(2).map do |temperature|
      flux = @calculator.net_radiative_flux(temperature)
      [50 + temperature * 4.75, 220 - [flux, 0].max / @chart_max * 180].map { |n| n.round(2) }.join(",")
    end.join(" ")
  end
end
