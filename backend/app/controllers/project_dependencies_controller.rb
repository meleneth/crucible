# frozen_string_literal: true

class ProjectDependenciesController < ApplicationController
  before_action :load_project
  before_action { response.headers["Cache-Control"] = "no-store" }

  def create
    change do |manifest|
      attributes = params.require(:dependency).permit(:name, :url, :ref, :version, :require).to_h
      manifest + [attributes]
    end
  end

  def destroy
    change do |manifest|
      manifest.reject { |row| row.fetch("name") == params[:name] }
    end
  end

  def refresh
    change { |manifest| manifest }
  end

  def artifact
    revision = @project.revisions.find(params[:revision_id])
    overlay = revision.dependency_overlay
    return head :not_found unless overlay && overlay.digest == params[:digest]
    send_data overlay.artifact, type: "application/octet-stream", disposition: "inline"
  end

  private

  def load_project
    @project = Project.find(params[:project_id])
  end

  def change
    head = @project.head_revision
    raise ProjectWorkspace::Conflict.new(head) unless head.id == params[:expected_revision_id]
    manifest = head.dependency_overlay&.manifest || []
    overlay = DependencyOverlayBuilder.new.build(yield(manifest))
    ProjectWorkspace.new(@project).set_dependency_overlay(overlay, expected_revision_id: head.id)
    redirect_to project_path(@project), notice: "Dependencies updated. Approve execution on project load.", status: :see_other
  rescue DependencyOverlayBuilder::Failure, ProjectWorkspace::Conflict, ActiveRecord::RecordInvalid => error
    redirect_to project_path(@project), alert: error.message, status: :see_other
  end
end
