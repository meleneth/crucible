# frozen_string_literal: true

module Crucible
  # A query-scoped coverage audit of two independent typed classifications.
  module ClassificationMatrix
    MAX_AXIS = 64
    MAX_RULES = 1024

    def self.compile(spec, definition, domain)
      return nil unless spec
      row_field, column_field = spec.values_at(:rows, :columns)
      raise Invalid, "Matrix axes must differ" if row_field == column_field
      properties = domain.definition(definition)[:properties]
      row_catalog, column_catalog = [row_field, column_field].map do |field|
        properties[field]&.fetch(:catalog, nil) || raise(Invalid, "Matrix axis must be a classification: #{field}")
      end
      rules = spec[:rules]
      keys = rules.map { |rule| [rule[:row], rule[:column]] }
      raise Invalid, "Duplicate matrix expectation" unless keys.uniq == keys
      rules.each do |rule|
        if (spec[:row_values] && !spec[:row_values].include?(rule[:row])) ||
           (spec[:column_values] && !spec[:column_values].include?(rule[:column]))
          raise Invalid, "Matrix expectation outside selected axes"
        end
      end
      spec.merge(row_catalog: row_catalog, column_catalog: column_catalog)
    end

    def self.project(spec, workspace, ids)
      records = workspace.records
      axes = [[:row_catalog, :row_values], [:column_catalog, :column_values]].map do |catalog_key, values_key|
        catalog = spec.fetch(catalog_key)
        entries = records.filter_map do |(type, id), fields|
          [id, fields[:display]] if type == catalog
        end.to_h
        requested = spec[values_key] || entries.keys.sort_by(&:to_s)
        {values: requested.filter_map { |id| {id: id, label: entries[id]} if entries.key?(id) },
         missing: requested.reject { |id| entries.key?(id) }}
      end
      rows, columns = axes.map { |axis| axis[:values] }
      row_ids, column_ids = [rows, columns].map { |axis| axis.map { |entry| entry[:id] } }
      unresolved = spec[:rules].reject { |rule| row_ids.include?(rule[:row]) && column_ids.include?(rule[:column]) }
      result = {rows: rows.take(MAX_AXIS), columns: columns.take(MAX_AXIS), missing_rows: axes[0][:missing],
        missing_columns: axes[1][:missing], unresolved_rules: unresolved}
      return result.merge(status: :too_large, cells: []) if rows.size > MAX_AXIS || columns.size > MAX_AXIS

      rules = spec[:rules].to_h { |rule| [[rule[:row], rule[:column]], rule[:kind]] }
      observed = Hash.new { |hash, key| hash[key] = [] }
      unclassified = 0
      outside = 0
      ids.each do |id|
        row, column = records.fetch(id).values_at(spec[:rows], spec[:columns])
        if row.nil? || column.nil?
          unclassified += 1
        elsif row_ids.include?(row) && column_ids.include?(column)
          observed[[row, column]] << id
        else
          outside += 1
        end
      end
      cells = rows.map do |row|
        columns.map do |column|
          key = [row[:id], column[:id]]
          members = observed.fetch(key, [])
          requirement = rules[key]
          state = case requirement
          when :expected then members.empty? ? :missing : :present
          when :excluded then members.empty? ? :not_applicable : :unexpected
          else members.empty? ? :unspecified : :unplanned
          end
          {status: state, count: members.size, records: members}
        end
      end
      result.merge(status: :ready, cells: cells, unclassified: unclassified, outside_axes: outside,
        counts: cells.flatten.group_by { |cell| cell[:status] }.transform_values(&:size))
    end
  end
end
