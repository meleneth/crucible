Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  # get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  # get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  resources :projects, only: %i[index create show] do
    member do
      get :initial, to: "workbenches#initial"
      post :preview_source, to: "workbenches#preview"
      post :save_source, to: "workbenches#save"
      post :edit_source, to: "workbenches#edit"
      post :meta_draft, to: "workbenches#meta_draft"
      get :source
      get :meta_source
    end
    post "dependencies", to: "project_dependencies#create", as: :dependencies
    post "dependencies/refresh", to: "project_dependencies#refresh", as: :refresh_dependencies
    delete "dependencies/:name", to: "project_dependencies#destroy", as: :dependency, constraints: {name: /[a-zA-Z0-9_.-]+/}, format: false
    get "dependencies/:revision_id/:digest", to: "project_dependencies#artifact", as: :dependency_artifact
    resources :revisions, controller: "project_revisions", only: %i[index show] do
      post :restore, on: :member
    end
  end
  get "workbench", to: redirect("/projects")
  root "projects#index"
end
