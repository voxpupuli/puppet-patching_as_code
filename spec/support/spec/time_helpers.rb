# frozen_string_literal: true

# Freeze the clock (the ISO string is interpreted as UTC) that Puppet language
# functions see, i.e. Timestamp() with no arguments. This only stubs
# Puppet::Pops::Time::Timestamp.now; code that calls Ruby's Time.now directly
# (such as the last_run and high_prio_last_run functions) is not affected, and
# the specs for those stub Time.now themselves.
module PatchingTimeHelpers
  def freeze_puppet_time(iso)
    ts = Puppet::Pops::Time::Timestamp.from_time(Time.parse("#{iso} UTC").utc)
    allow(Puppet::Pops::Time::Timestamp).to receive(:now).and_return(ts)
  end
end

RSpec.configure { |c| c.include PatchingTimeHelpers }
