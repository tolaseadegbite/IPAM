Rails.application.routes.draw do
  resources :chats, except: [ :edit ] do
    resources :messages, only: [ :index, :create ]
  end
  resources :models, only: [ :index, :show ] do
    collection do
      post :refresh
    end
  end
  mount MissionControl::Jobs::Engine, at: "/jobs"
  mount Flightdeck::Engine, at: "/flightdeck"
  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?
  mount PgReports::Engine, at: "/pg_reports"  if Rails.env.development?

  get  "sign_in", to: "sessions#new"
  post "sign_in", to: "sessions#create"
  get "account", to: "home#index"
  resources :sessions, only: [ :index, :destroy ]
  resources :api_tokens, only: %i[create destroy]
  resource  :password, only: [ :edit, :update ]
  namespace :identity do
    resource :email,              only: [ :edit, :update ]
    resource :email_verification, only: [ :show, :create ]
    resource :password_reset,     only: [ :new, :edit, :create, :update ]
  end
  namespace :authentications do
    resources :events, only: :index
  end
  post "users/:user_id/masquerade", to: "masquerades#create", as: :user_masquerade

  namespace :admin do
    resources :users, except: [ :show ]
  end

  resource :dashboard, only: [ :show ] do
    post :scan
  end

  # --- Core Resources ---
  resources :branches

  resources :departments do
    collection do
      get :select_options
    end
  end

  # Standalone routes for Lists to handle generic queries
  resources :lists, only: [] do
    collection do
      get :select_options # Generates: select_options_lists_path
    end
  end

  resources :boards do
    resources :cards, only: [ :index ]
    resources :lists, shallow: true, only: [ :new, :create, :edit, :update, :destroy ] do
      member do
        patch :move
      end
    end
  end

  resources :cards, except: [ :index, :show ] do
    collection do
      get :select_assets # /cards/select_assets?asset_type=Device
    end
    member do
      patch :move
      patch :toggle_complete
      patch :step_progress
      patch :participate
    end
  end

  resources :employees do
    collection do
      get :select_options # New endpoint
    end
  end

  # --- Network Management ---
  resources :subnets

  resources :ip_addresses, only: %i[index show edit update] do
    member do
      patch :reclaim
    end
    collection do
      get :select_options # New endpoint
    end
  end

  # --- Asset Management ---
  resources :devices do
    member do
      get :edit_status
    end

    collection do
      get :select_options
    end
  end

  # Auditing
  resources :versions, only: [ :index ]

  get "search", to: "search#index"
  get "palette", to: "palette#index"

  get "docs", to: "docs#index"
  get "docs/:page", to: "docs#show", as: :doc_page

  resources :notifications, only: [ :index, :update ]

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      resources :subnets, only: %i[index show]
      resources :ip_addresses, only: %i[index show]
      resources :devices, only: %i[index show]
    end
  end

  # --- Root Path ---
  # The dashboard or main inventory list
  root "dashboards#show"

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  # Defines the root path route ("/")
  # root "posts#index"
end
