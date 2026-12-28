Rails.application.routes.draw do
  devise_for :users, controllers: {
    sessions: "users/sessions",
    registrations: "users/registrations",
    omniauth_callbacks: "users/omniauth_callbacks"
  }

  resources :clippings, only: :destroy

  # The API speaks only JSON, whatever the Accept header or path suffix. In any other format Devise would redirect a
  # refused request to the login and store its path, which may hold a page URL, in the session.
  namespace :api, format: false, defaults: { format: :json } do
    namespace :v1 do
      resources :clippings, only: %i[ index create ]
      resource :session, only: :show
    end
  end

  # Swagger UI and the OpenAPI file it shows (config/initializers/api_docs.rb)
  if Rails.env.development?
    mount Rswag::Ui::Engine => "/api-docs"
    mount Rswag::Api::Engine => "/api-docs"
  end

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  root "clippings#index"
end
