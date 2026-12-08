# frozen_string_literal: true, encoding: ASCII-8BIT

require 'couchbase-orm/proxies/results_proxy'

module CouchbaseOrm
    class N1qlProxy
        def initialize(proxyfied)
            @proxyfied = proxyfied
        end

        def results(*_params, &block)
            @results = nil if @current_query != to_s
            @current_query = to_s
            return @results if @results

            CouchbaseOrm.logger.debug { 'Query - ' + to_s }

            results = @proxyfied.rows
            results = results.map { |r| block.call(r) } if block
            @results = ResultsProxy.new(results.to_a)
        end

        def to_s
            @proxyfied.to_s.tr("\n", ' ')
        end

        # Resolution order: methods defined on the proxy (including Object's
        # public ones), then the public methods of the wrapped object, then the
        # results (Array-like calls).
        def method_missing(m, *args, &block)
            if @proxyfied.respond_to?(m)
                ret = @proxyfied.public_send(m, *args, &block)
                ret.is_a?(@proxyfied.class) ? self : ret
            else
                results.send(m, *args, &block)
            end
        end
        ruby2_keywords(:method_missing) if respond_to?(:ruby2_keywords, true)

        def respond_to_missing?(m, include_private = false)
            @proxyfied.respond_to?(m) || super
        end
    end
end
