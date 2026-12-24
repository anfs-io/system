# frozen_string_literal: true

module Anfs
  # Every kind is listed again this often (seconds) whatever happens: the slow reconcile behind
  # the bus's events (an app's poller), and all a kind with no events of its own gets besides the
  # commands run from here.
  RECONCILE = 300

  # The verb a row's DELETE runs (Kind#action_request)
  REMOVE = "remove"
  # Where what belongs to no organisation is in anfs's ui (anfs-ky0g6): every kind's whole list,
  # Events. An app whose pages are all its own (the fleet's) sets Anfs::UIKit.top to "" instead.
  ADMIN = "/admin"

  # A path an app or a plugin declares (/items/x) where it is answered: under an organisation
  # (/lgat/items/x) when org is one (its name, or anything with a name), else under the app's top
  # (Anfs::UIKit.top: /admin/items/x in anfs's ui, /items/x in the fleet's). A path already there,
  # or not a path, is as it is.
  def self.place(org, path)
    path = path.to_s
    org = org.name if org.respond_to?(:name)
    base = org.to_s.empty? ? UIKit.top : "/#{org}"
    return path if !path.start_with?("/") || base.empty? || path == base || path.start_with?("#{base}/", "#{base}?")

    "#{base}#{path}"
  end

  # A row's subject in a path (a package, source/name; a skill, owner/repo:skill), and one with
  # its verb after it: the apps' :row and :row_verb matchers
  ROW_SUBJECT = %r{[a-z0-9][\w.:@+/-]*}
  ROW_VERB = /[a-z][a-z-]*/

  KIND_DEFAULTS = { unset: nil, sourced: true, action: nil, fix: nil, every: RECONCILE, help: {}, grouped: false,
                    tags: {}, tip: nil, subjects: {} }.freeze

  # One kind of asset: the list command that reports it, how often to ask, and how to read a
  # row (core AGENTS.md "Lists and --json"). Every list's first key is the resource, `source/name`
  # (`id`), and `status` is the second; `unset` names a null status (a string, or from the row).
  # `columns` is header => JSON key, and doubles as the whitelist of what is ever rendered.
  #
  # A row's source is what comes before the / of its resource; a plain name (a machine run from
  # an image) has none, nor do the lists that are not of a source's resources (`sourced: false`).
  # A source's own row is its source (`sourced: :self`). A resource whose id is a path that may be
  # the source alone (wsm's root space `lgat`) has its first segment as the source (`sourced: :first`).
  #
  # `action` says what can be done to a row, as [verb, subject] or nil: the one command that
  # moves it out of the state it is in. The subject is the qualified resource. `fix` is a second,
  # offered where the row's status is explained (a space's page): the command that puts right what
  # its status says, as [verb, subject, label] or nil. The app runs either, and nothing else
  # (Kinds#offers? through the app's act).
  #
  # `statuses` is every status the list can show (`unset` included), by tone, each with what it
  # means and what to do about it: the Status column's help, and the tones (Anfs.tone). `help` is
  # the same for another column, by its header.
  #
  # `grouped` shows the rows by source, one group each (Packages). `tags` names the columns of a
  # list shown as tags, with the filter word of each (`categories` => `category`: category:pde).
  # `tip` is the key whose text is the first cell's tooltip (a package's description).
  #
  # A kind is the app's (anfs's ui declares sources, packages, spaces...) or a plugin's (pcm's
  # declares containers: Anfs::Plugin#kind), registered in Anfs::KINDS either way.
  Kind = Data.define(:key, :label, :tool, :args, :every, :id, :columns, :unset, :sourced, :action, :fix, :statuses,
                     :help, :grouped, :tags, :tip, :subjects) do
    def initialize(**fields) = super(**KIND_DEFAULTS, **fields)

    # Up or down by resource, for a row whose status says which (pcm's containers, pmm's
    # machines). Nothing for a resource shadowed by another source: it is listed and nothing else.
    def self.toggle(id)
      lambda do |row|
        status = row.status.to_s
        [status.start_with?("running") ? "down" : "up", row.public_send(id)] unless status.include?("shadowed")
      end
    end

    def command = [tool, *args, "--json"].join(" ")

    # Its page, every row of it (Admin's in anfs's ui, anfs-ky0g6; an organisation's are /<org>/<key>)
    def path = "#{UIKit.top}/#{key}"

    # The command as core AGENTS.md's keys table names it.
    def list = [tool, *args].join(" ")

    # The toolkit API's method that lists it (pmm image list: pmm.image.list)
    def list_method = [tool, *args].join(".")

    # A row's action as a job runs it: the typed method of its tool's group and the verb (ppm
    # install: client.ppm.package.install), the subject the param `subjects` names for the verb. Every
    # command takes -y (core AGENTS.md): the click was the answer.
    def action_call(verb, subject)
      param = subjects.fetch(verb) { raise ArgumentError, "#{key}: no subject param for #{verb}" }
      RPC.request do |anfs|
        group = args[...-1].reduce(anfs.public_send(tool)) { |on, word| on.public_send(word) }
        group.public_send(verb, param => subject)
      end
    end

    # A row's action as a request, the verb on the row (the Roda apps standard, anfs-1kqgu):
    # remove is DELETE /<kind>/<subject>, any other verb POST /<kind>/<subject>/<verb>. The apps'
    # routes match this shape (their :row and :row_verb matchers). [method, path]
    def action_request(verb, subject)
      verb == REMOVE ? ["delete", "#{path}/#{subject}"] : ["post", "#{path}/#{subject}/#{verb}"]
    end

    # Whether [verb, subject] is what the row offers: its action, or its fix
    def offers?(row, verb, subject)
      [action, fix].compact.any? { it[row]&.first(2) == [verb, subject] }
    end

    # Where a command's page (/commands/<id>) links back to
    def back = [path, "Back to #{label.downcase}"]

    def status = ->(row) { row.status || (unset.respond_to?(:call) ? unset[row] : unset) }

    # status => what it means, healthiest first.
    def meanings = statuses.values.reduce({}, :merge)

    def source
      lambda do |row|
        value = row.public_send(id).to_s
        next value if sourced == :self
        next value.split("/", 2).first if sourced == :first && !value.empty?

        value.split("/", 2).first if sourced && value.include?("/")
      end
    end
  end

  # The kinds this process shows, by key, in the order they were registered: the app's own, then
  # each plugin's as it loads (a plugin reloaded in development registers its kinds again, in their
  # place). A Hash, so a page reads it as one (KINDS.fetch("packages"), KINDS.each_value).
  class Kinds < Hash
    class Taken < StandardError; end

    # kind under its key; owner: who declares it (the app: nil; a plugin: its name). A key another
    # owner holds is refused (Taken)
    def register(kind, owner: nil)
      holder = owners.fetch(kind.key, owner)
      raise Taken, "the kind #{kind.key} is #{holder ? "plugin #{holder}'s" : "the app's"}" if holder != owner

      owners[kind.key] = owner
      self[kind.key] = kind
      Anfs.forget_tones
      kind
    end

    # Takes away a plugin's kinds (it failed to load again), or one key
    def unregister(key) = owners.delete(key).then { delete(key) }.tap { Anfs.forget_tones }

    # The plugin that declared it, nil for the app's
    def owner(key) = owners[key]

    private

    def owners = (@owners ||= {})
  end

  KINDS = Kinds.new

  TONE_ORDER = %i[good warn bad mute].freeze

  # status => tone, from every kind's statuses and the jobs'. A word means one tone wherever it is
  # shown; one no list declares is :mute.
  def self.tones
    @tones ||= [*KINDS.values.map(&:statuses), Jobs::STATUSES]
               .flat_map { |by_tone| by_tone.flat_map { |tone, statuses| statuses.keys.map { [it, tone] } } }
               .to_h.freeze
  end

  def self.forget_tones = (@tones = nil)

  def self.tone(status) = tones.fetch(status, :mute)

  # [[status, count], ...] for a kind's rows, healthiest first.
  def self.tally(kind, rows)
    rows.map { kind.status[it].to_s }.tally.sort_by { |status, count| [TONE_ORDER.index(tone(status)), -count] }
  end
end
