Rails.application.routes.draw do
  root "scenarios#index"
  get "calculate", to: "scenarios#index"
  get "debris", to: "scenarios#debris", as: :debris
  get "fleet-design", to: "scenarios#fleet_design", as: :fleet_design
  get "up" => "rails/health#show", as: :rails_health_check
end
