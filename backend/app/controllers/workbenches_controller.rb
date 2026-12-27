# frozen_string_literal: true

class WorkbenchesController < ApplicationController
  before_action :load_project
  before_action { response.headers["Cache-Control"] = "no-store" }

  rescue_from Crucible::Invalid do |error|
    render json: {error: error.message}, status: :unprocessable_content
  end

  rescue_from ProjectWorkspace::Conflict do |error|
    render json: {error: error.message, current_revision_id: error.current_revision_id}, status: :conflict
  end

  def initial
    render json: ProjectWorkspace.new(@project).load
  end

  def preview
    render json: ProjectWorkspace.new(@project).preview(source: params[:source], seeds: params[:seeds],
      expected_revision_id: params[:expected_revision_id], meta_source: params[:meta_source])
  end

  def save
    render json: ProjectWorkspace.new(@project).save(source: params[:source], seeds: params[:seeds],
      expected_revision_id: params[:expected_revision_id], meta_source: params[:meta_source])
  end

  # A pure draft transform: no project revision is appended here.
  def meta_draft
    operation = params[:operation]
    if operation && !operation.is_a?(ActionController::Parameters)
      raise Crucible::Invalid, "Expected meta-DSL operation"
    end
    result = Crucible::MetaDocument.handle({"source" => params[:source],
      "operation" => operation&.to_unsafe_h, "expected_revision" => params[:expected_revision]})
    render json: result, status: result[:ok] ? :ok : :unprocessable_content
  end

  def edit
    operation = params[:operation]
    unless operation.is_a?(ActionController::Parameters)
      raise Crucible::Invalid, "Expected edit operation"
    end
    render json: ProjectWorkspace.new(@project).edit(operation: operation,
      source_revision: params[:revision], expected_revision_id: params[:expected_revision_id])
  end

  private

  def load_project
    @project = Project.find(params[:id])
  end
end
