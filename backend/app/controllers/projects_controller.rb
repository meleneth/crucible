# frozen_string_literal: true

class ProjectsController < ApplicationController
  def index
    @projects = Project.order(updated_at: :desc, id: :asc)
  end

  def create
    attributes = params.require(:project).permit(:name, :starter)
    project = ProjectWorkspace.create!(name: attributes[:name].to_s.strip, starter: attributes[:starter])
    redirect_to project_path(project), status: :see_other
  rescue ActiveRecord::RecordInvalid, Crucible::Invalid => error
    @projects = Project.order(updated_at: :desc, id: :asc)
    @project_name = attributes&.[](:name)
    @starter = attributes&.[](:starter)
    flash.now[:alert] = error.message
    render :index, status: :unprocessable_content
  end

  def show
    @project = Project.find(params[:id])
    @head_revision = @project.head_revision
    render "workbenches/show"
  end

  def meta_source
    project = Project.find(params[:id])
    revision = project.head_revision
    send_data revision.meta_source, filename: "crucible-#{project.id}-r#{revision.number}-meta.rb",
      type: "text/plain; charset=utf-8", disposition: "attachment"
  end

  def source
    project = Project.find(params[:id])
    revision = project.head_revision
    send_data revision.source, filename: "crucible-#{project.id}-r#{revision.number}.rb",
      type: "text/plain; charset=utf-8", disposition: "attachment"
  end
end
