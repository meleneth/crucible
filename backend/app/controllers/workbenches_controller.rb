# frozen_string_literal: true

class WorkbenchesController < ApplicationController
  rescue_from Crucible::Invalid do |error|
    render json: {error: error.message}, status: :unprocessable_entity
  end

  def show
  end

  def initial
    render json: WorkbenchPreview.new.initial
  end

  def preview
    render json: WorkbenchPreview.new.preview(source: params[:source], seeds: params[:seeds])
  end

  def edit
    operation = params[:operation]
    unless operation.is_a?(ActionController::Parameters)
      raise Crucible::Invalid, "Expected edit operation"
    end
    render json: WorkbenchPreview.new.edit(source: params[:source], seeds: params[:seeds],
      revision: params[:revision], operation: operation)
  end
end
