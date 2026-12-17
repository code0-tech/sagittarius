# frozen_string_literal: true

module StorageEntries
  # Resolves paths of a project's file tree. Paths are absolute within the project ("/a/b/c.pdf"); a path
  # without a leading "/" is resolved against the root as well, and "" or "/" is the root itself. Lookups
  # only see committed files, as pending uploads do not own a name yet.
  #
  # Authorization is up to the callers.
  class Path
    attr_reader :segments

    # nil when the path is not valid (an empty, "." or ".." segment, or a segment longer than allowed).
    def self.parse(path)
      value = path.to_s
      return new([], directory: true) if value.empty? || value == '/'

      segments = value.delete_prefix('/').split('/', -1)
      directory = segments.last == ''
      segments.pop if directory
      return nil unless segments.all? { |segment| StorageEntryName.valid?(segment) }

      new(segments, directory: directory)
    end

    def initialize(segments, directory: false)
      @segments = segments
      @directory = directory
    end

    def root?
      segments.empty?
    end

    # Written with a trailing "/", so it can only mean a folder.
    def directory?
      @directory
    end

    def name
      segments.last
    end

    def parent
      self.class.new(segments[0...-1], directory: true)
    end

    def to_s
      "/#{segments.join('/')}"
    end

    # The folder at this path: nil for the root, or :missing when a segment does not exist or is a file.
    def find_folder(project)
      segments.reduce(nil) do |parent, segment|
        folder = StorageFolder.find_by(project: project, parent: parent, name: segment)
        return :missing if folder.nil?

        folder
      end
    end

    # The folder at this path, creating all missing folders like `mkdir -p`: nil for the root, or :file when
    # a file is in the way. `from` resolves the path relative to that folder instead of the root.
    def ensure_folder(project, created_by:, from: nil)
      segments.reduce(from) do |parent, segment|
        folder = find_or_create_folder(project, parent, segment, created_by)
        return :file if folder.nil?

        folder
      end
    end

    # The committed file or the folder at this path, or nil.
    def find_entry(project)
      return nil if root?

      parent_folder = parent.find_folder(project)
      return nil if parent_folder == :missing

      StorageFolder.find_by(project: project, parent: parent_folder, name: name) ||
        (!directory? && StorageObject.status_committed.find_by(project: project, folder: parent_folder,
                                                               file_name: name)) ||
        nil
    end

    private

    # nil when a file of that name is in the way.
    def find_or_create_folder(project, parent, name, created_by)
      existing = StorageFolder.find_by(project: project, parent: parent, name: name)
      return existing if existing

      folder = StorageFolder.new(project: project, parent: parent, name: name, created_by: created_by)
      saved = StorageFolder.transaction(requires_new: true) { folder.save }
      # A concurrent mkdir may have committed between the lookup and validation.
      saved ? folder : StorageFolder.find_by(project: project, parent: parent, name: name)
    rescue ActiveRecord::RecordNotUnique
      # created concurrently
      StorageFolder.find_by(project: project, parent: parent, name: name)
    end
  end
end
