# frozen_string_literal: true

require 'json'
require 'open3'
require 'fileutils'

module Nisala
  class Db
    class Error < StandardError; end

    def self.db_path
      @db_path ||= File.expand_path('../db/nisala_villa.sqlite3', __dir__)
    end

    def self.db_path=(path)
      @db_path = path
    end

    def self.schema_path
      File.expand_path('../db/schema.sql', __dir__)
    end

    def self.init!
      FileUtils.mkdir_p(File.dirname(db_path))
      schema = File.read(schema_path)
      run_raw_sql(schema, json_output: false)
      true
    end

    def self.escape_value(val)
      case val
      when nil
        'NULL'
      when Integer
        val.to_s
      when Float
        raise Error, "Invalid float value" unless val.finite?
        val.to_s
      when TrueClass
        '1'
      when FalseClass
        '0'
      else
        str = val.to_s.delete("\0")
        "'" + str.gsub("'", "''") + "'"
      end
    end

    def self.bind_sql(sql, params = [])
      return sql if params.nil? || params.empty?

      idx = 0
      bound = sql.gsub('?') do
        raise Error, "Missing bind parameter at index #{idx}" if idx >= params.length
        val = escape_value(params[idx])
        idx += 1
        val
      end
      raise Error, "Too many bind parameters (#{params.length} given, #{idx} expected)" if idx != params.length
      bound
    end

    def self.query(sql, params = [])
      bound = bind_sql(sql, params)
      out = run_raw_sql("PRAGMA foreign_keys = ON;\n#{bound};", json_output: true)
      return [] if out.strip.empty?
      JSON.parse(out)
    end

    def self.query_one(sql, params = [])
      query(sql, params).first
    end

    def self.execute(sql, params = [])
      bound = bind_sql(sql, params)
      run_raw_sql("PRAGMA foreign_keys = ON;\n#{bound};", json_output: false)
      true
    end

    def self.insert(sql, params = [])
      bound = bind_sql(sql, params)
      script = "PRAGMA foreign_keys = ON;\n#{bound};\nSELECT last_insert_rowid() AS id;"
      out = run_raw_sql(script, json_output: true)
      rows = out.strip.empty? ? [] : JSON.parse(out)
      rows.first ? rows.first['id'].to_i : nil
    end

    # Execute an array of [sql, params] atomically inside BEGIN IMMEDIATE.
    # For conditional booking prevention, callers can pass a check_sql or run custom SQL block.
    def self.run_atomic_script(sql_statements)
      script = +"PRAGMA foreign_keys = ON;\nBEGIN IMMEDIATE;\n"
      sql_statements.each do |item|
        if item.is_a?(Array)
          script << bind_sql(item[0], item[1] || []) << ";\n"
        else
          script << item.to_s << ";\n"
        end
      end
      script << "COMMIT;\n"
      run_raw_sql(script, json_output: false)
      true
    end

    def self.run_raw_sql(sql, json_output: false)
      args = ['/usr/bin/sqlite3', '-bail', '-cmd', '.timeout 5000']
      args << '-json' if json_output
      args << db_path
      stdout, stderr, status = Open3.capture3(*args, stdin_data: sql)
      unless status.success?
        raise Error, "SQLite error: #{stderr.strip}"
      end
      stdout
    end
  end
end
