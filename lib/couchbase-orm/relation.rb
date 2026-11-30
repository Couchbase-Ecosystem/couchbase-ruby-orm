module CouchbaseOrm
    module Relation
        extend ActiveSupport::Concern

        class CouchbaseOrm_Relation
            def initialize(model:, where: where = nil, order: order = nil, limit: limit = nil, _not: _not = false, strict_loading: strict_loading = false, query_options: query_options = {})
                CouchbaseOrm::logger.debug "CouchbaseOrm_Relation init: #{model} where:#{where.inspect} not:#{_not.inspect} order:#{order.inspect} limit: #{limit} strict_loading: #{strict_loading}"
                @model = model
                @limit = limit
                @where = []
                @order = {}
                @order = merge_order(**order) if order
                @where = merge_where(where, _not) if where
                @strict_loading = strict_loading
                @query_options = query_options || {}
                CouchbaseOrm::logger.debug "- #{to_s}"
            end

            def to_s
                "CouchbaseOrm_Relation: #{@model} where:#{@where.inspect} order:#{@order.inspect} limit: #{@limit} strict_loading: #{@strict_loading}"
            end

            def to_n1ql
                bucket_name = @model.bucket.name
                where = build_where_with_params(nil)
                order = build_order
                limit = build_limit
                "select raw meta().id from `#{bucket_name}` where #{where} order by #{order} #{limit}"
            end

            def to_n1ql_with_params
                bucket_name = @model.bucket.name
                params = []
                where = build_where_with_params(params)
                order = build_order
                limit = build_limit
                ["select raw meta().id from `#{bucket_name}` where #{where} order by #{order} #{limit}", params]
            end

            # Server-side count: no order by, and the relation limit (if any) is
            # applied inside a subquery so the result is min(count, limit).
            def to_n1ql_count_with_params
                bucket_name = @model.bucket.name
                params = []
                where = build_where_with_params(params)
                if @limit
                    ["select raw count(1) from (select raw meta().id from `#{bucket_name}` where #{where} #{build_limit}) as t", params]
                else
                    ["select raw count(1) from `#{bucket_name}` where #{where}", params]
                end
            end

            def execute(n1ql_query, params = [])
                result = @model.cluster.query(n1ql_query, build_query_options(positional_parameters: params))
                CouchbaseOrm.logger.debug { "Relation query: #{n1ql_query} params: #{params.inspect} return #{result.rows.to_a.length} rows" }
                N1qlProxy.new(result)
            end

            def query
                CouchbaseOrm::logger.debug("Query: #{self}")
                n1ql_query, params = to_n1ql_with_params
                execute(n1ql_query, params)
            end

            def update_all(**cond)
                bucket_name = @model.bucket.name
                params = []
                where = build_where_with_params(params)
                limit = build_limit
                update = build_update_with_params(params, **cond)
                n1ql_query = "update `#{bucket_name}` set #{update} where #{where} #{limit}"
                execute(n1ql_query, params)
            end

            def ids
                query.to_a
            end

            def strict_loading
                CouchbaseOrm_Relation.new(**initializer_arguments.merge(strict_loading: true))
            end

            def strict_loading?
                !!@strict_loading
            end

            def with(opts = {})
                CouchbaseOrm_Relation.new(**initializer_arguments.merge(query_options: @query_options.merge(opts)))
            end

            def first
                n1ql_query, params = self.limit(1).to_n1ql_with_params
                result = @model.cluster.query(n1ql_query, build_query_options(positional_parameters: params))
                return unless (first_id = result.rows.to_a.first)

                @model.find(first_id, with_strict_loading: @strict_loading)
            end

            def last
                n1ql_query, params = to_n1ql_with_params
                result = @model.cluster.query(n1ql_query, build_query_options(positional_parameters: params))
                last_id = result.rows.to_a.last
                @model.find(last_id, with_strict_loading: @strict_loading) if last_id
            end

            def count
                n1ql_query, params = to_n1ql_count_with_params
                result = @model.cluster.query(n1ql_query, build_query_options(positional_parameters: params))
                result.rows.to_a.first.to_i
            end

            def empty?
                return true if @limit && @limit.to_i <= 0

                where_params = []
                where = build_where_with_params(where_params)
                n1ql_query = "select raw meta().id from `#{@model.bucket.name}` where #{where} limit 1"
                result = @model.cluster.query(n1ql_query, build_query_options(positional_parameters: where_params))
                result.rows.to_a.empty?
            end

            def pluck(*fields)
                map do |model|
                    if fields.length == 1
                        model.send(fields.first)
                    else
                        fields.map do |field|
                            model.send(field)
                        end
                    end
                end
            end

            alias :size :count
            alias :length :count

            def to_ary
                ids = query.results
                return [] if ids.empty?
                Array(ids && @model.find(ids, with_strict_loading: @strict_loading))
            end

            alias :to_a :to_ary

            delegate :each, :map, :collect, :find, :filter, :reduce, :to => :to_ary

            def [](*args)
                to_ary[*args]
            end

            def delete_all
                CouchbaseOrm::logger.debug{ "Delete all: #{self}" }
                ids = query.to_a
                @model.bucket.default_collection.remove_multi(ids) unless ids.empty?
            end

            def where(string_cond=nil, **conds)
                CouchbaseOrm_Relation.new(**initializer_arguments.merge(where: merge_where(conds)+string_where(string_cond)))
            end

            def find_by(**conds)
                CouchbaseOrm_Relation.new(**initializer_arguments.merge(where: merge_where(conds))).first
            end

            def not(**conds)
                CouchbaseOrm_Relation.new(**initializer_arguments.merge(where: merge_where(conds, _not: true)))
            end

            def order(*lorder, **horder)
                CouchbaseOrm_Relation.new(**initializer_arguments.merge(order: merge_order(*lorder, **horder)))
            end

            def limit(limit)
                CouchbaseOrm_Relation.new(**initializer_arguments.merge(limit: limit))
            end

            def all
                CouchbaseOrm_Relation.new(**initializer_arguments)
            end

            def scoping
                scopes = (Thread.current[@model.name] ||= [])
                scopes.push(self)
                result = yield
            ensure
                scopes.pop
                result
            end

            private

            def build_limit
                @limit ? "limit #{@limit}" : ""
            end

            def initializer_arguments
                { model: @model, order: @order, where: @where, limit: @limit, strict_loading: @strict_loading, query_options: @query_options }
            end

            def merge_order(*lorder, **horder)
                raise ArgumentError, "invalid order passed by list: #{lorder.inspect}, must be symbols" unless lorder.all? { |o| o.is_a? Symbol }
                raise ArgumentError, "Invalid order passed by hash: #{horder.inspect}, must be symbol -> :asc|:desc" unless horder.all? { |k, v| k.is_a?(Symbol) && [:asc, :desc].include?(v) }
                @order
                    .merge(Array.wrap(lorder).map{ |o| [o, :asc] }.to_h)
                    .merge(horder)
            end

            def merge_where(conds, _not = false)
                @where + (_not ? conds.to_a.map{|k,v|[k,v,:not]} : conds.to_a)
            end

            def string_where(string_cond, _not = false)
                return [] unless string_cond
                cond = "(#{string_cond})"
                [(_not ? [nil, cond, :not] : [nil, cond])]
            end

            def build_order
                order = @order.map do |key, value|
                    "#{key} #{value}"
                end.join(", ")
                order.empty? ? "meta().id" : order
            end

            def build_where_with_params(params)
                build_conds_with_params([[nil, "type = #{@model.quote(@model.design_document)}"]] + @where, params)
            end

            def build_conds_with_params(conds, params)
                conds.map do |key, value, opt|
                    if key
                        opt == :not ?
                            @model.build_not_match(key, value, params: params) :
                            @model.build_match(key, value, params: params)
                    else
                        value
                    end
                end.join(" AND ")
            end

            def build_update_with_params(params, **cond)
                cond.map do |key, value|
                    for_clause = ""
                    if value.is_a?(Hash) && value[:_for]
                        path_clause = value.delete(:_for)
                        var_clause = path_clause.to_s.split(".").last.singularize

                        _when = value.delete(:_when)
                        when_clause = _when ? build_conds_with_params(_when.to_a, params) : ""

                        _set = value.delete(:_set)
                        value = _set if _set

                        for_clause = " for #{var_clause} in #{path_clause} when #{when_clause} end"
                    end
                    if value.is_a?(Hash)
                        value.map do |k, v|
                            "#{key}.#{k} = #{v.nil? ? 'NULL' : @model.bind(v, params)}"
                        end.join(", ") + for_clause
                    else
                        "#{key} = #{value.nil? ? 'NULL' : @model.bind(value, params)}#{for_clause}"
                    end
                end.join(", ")
            end

            def build_query_options(positional_parameters: [])
                opts = CouchbaseOrm::N1ql.config.merge(@query_options)
                opts[:positional_parameters] = positional_parameters unless positional_parameters.empty?
                Couchbase::Options::Query.new(**opts)
            end

            def method_missing(method, *args, &block)
                if @model.respond_to?(method)
                    scoping {
                        @model.public_send(method, *args, &block)
                    }
                else
                    super
                end
            end
        end

        module ClassMethods
            def relation
                Thread.current[self.name]&.last || CouchbaseOrm_Relation.new(model: self)
            end

            delegate :ids, :update_all, :delete_all, :count, :empty?, :filter, :reduce, :find_by, to: :all

            delegate :where, :not, :order, :limit, :all, :strict_loading, :strict_loading?, :with, to: :relation
        end
    end
end
