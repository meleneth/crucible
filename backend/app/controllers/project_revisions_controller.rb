# frozen_string_literal: true

class ProjectRevisionsController < ApplicationController
  before_action :load_project

  def index
    @head = @project.head_revision
    @revisions = @project.revisions.select(:id, :number, :source_digest, :created_at).order(number: :desc)
  end

  def show
    @head = @project.head_revision
    @revision = @project.revisions.find(params[:id])
  end

  def restore
    ProjectWorkspace.new(@project).restore(revision_id: params[:id], expected_revision_id: params[:expected_revision_id])
    redirect_to project_path(@project), notice: "Source restored as the current revision.", status: :see_other
  rescue ProjectWorkspace::Conflict, Crucible::Invalid => error
    redirect_to project_revisions_path(@project), alert: error.message, status: :see_other
  end

  private

  def load_project
    @project = Project.find(params[:project_id])
  end
end
