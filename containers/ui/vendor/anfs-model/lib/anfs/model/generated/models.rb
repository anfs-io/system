# frozen_string_literal: true

# Generated from schema/anfs.openrpc.json (anfs: the toolkit API, 0.52.0) by
# generator/ (bin/generate model): do not edit; regenerate.

require_relative "anfs"
require_relative "ppm"
require_relative "psm"
require_relative "pcm"
require_relative "pmm"
require_relative "wsm"
require_relative "stm"
require_relative "agm"
require_relative "cxm"
require_relative "dsm"
require_relative "fleet"
require_relative "rsm"
require_relative "tsm"
require_relative "wim"

module Anfs
  # A noun one tool alone has, by its own name (Anfs::Space is Anfs::Model::Wsm::Space)
  Collection = ::Anfs::Model::Anfs::UiCollection
  Container = ::Anfs::Model::Pcm::Container
  Context = ::Anfs::Model::Cxm::Context
  Definition = ::Anfs::Model::Rsm::Definition
  Guard = ::Anfs::Model::Agm::Guard
  Harness = ::Anfs::Model::Agm::Harness
  Hook = ::Anfs::Model::Agm::Hook
  Image = ::Anfs::Model::Pmm::Image
  Item = ::Anfs::Model::Wim::Item
  Job = ::Anfs::Model::Agm::Job
  Machine = ::Anfs::Model::Pmm::Machine
  Message = ::Anfs::Model::Agm::Message
  Network = ::Anfs::Model::Pmm::Network
  Node = ::Anfs::Model::Fleet::Node
  Notice = ::Anfs::Model::Dsm::Notice
  Organization = ::Anfs::Model::Anfs::Organization
  Package = ::Anfs::Model::Ppm::Package
  Record = ::Anfs::Model::Dsm::Record
  Repo = ::Anfs::Model::Wsm::Repo
  Service = ::Anfs::Model::Anfs::Service
  Session = ::Anfs::Model::Agm::Session
  Source = ::Anfs::Model::Anfs::Source
  Space = ::Anfs::Model::Wsm::Space
  Stack = ::Anfs::Model::Stm::Stack
  Unit = ::Anfs::Model::Wim::Unit
end
