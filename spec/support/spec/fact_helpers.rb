# frozen_string_literal: true

# Shared setup for the specs of the module's custom facts (lib/facter/*.rb).
module PatchingFactHelpers
  # Reset Facter, optionally pin the kernel fact, then (re)load the fact
  # definition from lib/facter/<name>.rb. Fact resolution is lazy, so any
  # further stubs the example needs may be added after this call, as long as
  # they are in place before the fact value is read.
  def load_fact(name, kernel: nil)
    Facter.clear
    allow(Facter.fact(:kernel)).to receive(:value).and_return(kernel) if kernel
    load File.expand_path("../../../lib/facter/#{name}.rb", __dir__)
  end
end

RSpec.configure { |c| c.include PatchingFactHelpers }
