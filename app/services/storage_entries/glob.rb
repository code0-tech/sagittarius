# frozen_string_literal: true

module StorageEntries
  # Shell globs on file names (`*`, `?`, `[abc]`, `[!abc]`).
  module Glob
    module_function

    # Translates a shell glob into an anchored POSIX regular expression for PostgreSQL. Names never
    # contain "/", so `*` matches any run of characters.
    def to_regex(glob)
      regex = +'^'
      chars = glob.chars
      index = 0
      while index < chars.size
        char = chars[index]
        case char
        when '*' then regex << '.*'
        when '?' then regex << '.'
        when '['
          closing = ((index + 2)...chars.size).find { |position| chars[position] == ']' }
          if closing
            body = chars[(index + 1)...closing].join
            body = "^#{body[1..]}" if body.start_with?('!')
            regex << "[#{body.gsub('\\', '\\\\\\\\')}]"
            index = closing
          else
            regex << '\\['
          end
        else
          regex << (char.match?(/[[:alnum:]]/) ? char : "\\#{char}")
        end
        index += 1
      end
      regex << '$'
    end
  end
end
