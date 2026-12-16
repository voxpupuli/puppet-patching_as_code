# frozen_string_literal: true

require 'spec_helper'

describe 'patching_as_code_utc_offset fact' do
  subject(:fact) { Facter.fact(:patching_as_code_utc_offset) }

  before do
    load_fact('patching_as_code_utc_offset')
  end

  after { Facter.clear }

  it 'returns the local UTC offset in hours as a Float' do
    allow(Time).to receive(:now).and_return(Time.new(2026, 12, 17, 12, 0, 0, '+05:00'))
    expect(fact.value).to eq(5.0)
    expect(fact.value).to be_a(Float)
  end

  it 'returns a negative offset for zones west of UTC' do
    allow(Time).to receive(:now).and_return(Time.new(2026, 12, 17, 12, 0, 0, '-08:00'))
    expect(fact.value).to eq(-8.0)
  end

  it 'returns 0.0 for UTC' do
    allow(Time).to receive(:now).and_return(Time.new(2026, 12, 17, 12, 0, 0, '+00:00'))
    expect(fact.value).to eq(0.0)
  end

  # CURRENT behaviour, suspected module bug (to be filed separately): the fact
  # divides utc_offset by 3600 using integer division before converting to a
  # Float, so fractional-hour zones lose their fraction (and negative ones are
  # floored). is_patchday then applies the wrong offset on such nodes.
  it 'truncates the fraction of a half-hour offset (+05:30 gives 5.0)' do
    allow(Time).to receive(:now).and_return(Time.new(2026, 12, 17, 12, 0, 0, '+05:30'))
    expect(fact.value).to eq(5.0)
  end

  it 'floors a negative half-hour offset (-03:30 gives -4.0)' do
    allow(Time).to receive(:now).and_return(Time.new(2026, 12, 17, 12, 0, 0, '-03:30'))
    expect(fact.value).to eq(-4.0)
  end
end
