# A file uploaded with a multipart body, see `BodyParsingMiddleware`.
#
# The file at *path* is deleted after the request, move it to keep it.
# *filename* and *content_type* are sent by the client, don't trust them.
record Radbas::Framework::UploadedFile,
  # Where the upload was stored.
  path : String,
  # The file name sent by the client.
  filename : String,
  # The content type sent by the client.
  content_type : String?,
  # The size in bytes.
  size : Int64

# The files uploaded with a request, by field name. A field can hold several files,
# e.g. from `<input type="file" multiple>`.
#
# ```
# context.files["avatar"]           # => the first file of the field, raises if there is none
# context.files["avatar"]?          # => the first file of the field, or nil
# context.files.fetch_all("photos") # => all files of the field
# ```
class Radbas::Framework::UploadedFiles
  include Enumerable({String, UploadedFile})

  @files = {} of String => Array(UploadedFile)

  # Returns the first file of the field *name*. Raises `KeyError` if there is none.
  def [](name : String) : UploadedFile
    self[name]? || raise KeyError.new("Missing uploaded file: #{name.inspect}")
  end

  # Returns the first file of the field *name*, or `nil`.
  def []?(name : String) : UploadedFile?
    @files[name]?.try(&.first?)
  end

  # Returns all files of the field *name*, in the order they were sent.
  def fetch_all(name : String) : Array(UploadedFile)
    @files[name]?.try(&.dup) || [] of UploadedFile
  end

  def has_key?(name : String) : Bool
    @files.has_key?(name)
  end

  def empty? : Bool
    @files.empty?
  end

  # Yields the name and file of each upload.
  def each(& : {String, UploadedFile} ->) : Nil
    @files.each do |name, files|
      files.each { |file| yield({name, file}) }
    end
  end

  # :nodoc:
  def add(name : String, file : UploadedFile) : Nil
    (@files[name] ||= [] of UploadedFile) << file
  end
end
