Rails.application.routes.draw do
  root "scenarios#index"
  get "calculate", to: "scenarios#index"
  get "debris", to: "scenarios#debris", as: :debris
  get "up" => "rails/health#show", as: :rails_health_check
end
