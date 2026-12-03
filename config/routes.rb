Rails.application.routes.draw do
  root "scenarios#index"
  get "calculate", to: "scenarios#index"
  get "debris", to: "scenarios#debris", as: :debris
  get "fleet-design", to: "scenarios#fleet_design", as: :fleet_design
  get "energy-scale", to: "scenarios#energy_scale", as: :energy_scale
  get "up" => "rails/health#show", as: :rails_health_check
end
