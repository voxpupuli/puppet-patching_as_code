# frozen_string_literal: true

require 'spec_helper'

# December 2026: the 1st is a Tuesday. Thursdays fall on 3, 10, 17, 24, 31
# (so the 3rd Thursday is the 17th).
describe 'patching_as_code::is_patchday' do
  let(:facts) { { patching_as_code_utc_offset: 0 } }

  context 'on the 3rd Thursday of the month' do
    before { freeze_puppet_time('2026-12-17 12:00:00') }

    it { is_expected.to run.with_params('Thursday', 3, 'grp').and_return(true) }
    it { is_expected.to run.with_params('Thursday', [1, 3], 'grp').and_return(true) }
    it { is_expected.to run.with_params('Any', 3, 'grp').and_return(true) }
    # 'Any' means today's weekday, so the 17th is the 3rd occurrence only.
    it { is_expected.to run.with_params('Any', 2, 'grp').and_return(false) }
    it { is_expected.to run.with_params('Any', [1, 2, 4], 'grp').and_return(false) }
    it { is_expected.to run.with_params('Thursday', 2, 'grp').and_return(false) }
    it { is_expected.to run.with_params('Friday', 3, 'grp').and_return(false) }
    it { is_expected.to run.with_params('Thursday', [1, 2], 'grp').and_return(false) }
  end

  context 'on the 2nd Thursday of the month' do
    before { freeze_puppet_time('2026-12-10 12:00:00') }

    it { is_expected.to run.with_params('Thursday', 2, 'grp').and_return(true) }
    it { is_expected.to run.with_params('Thursday', 3, 'grp').and_return(false) }
  end

  context 'when the weekday is earlier than the weekday of the 1st of the month' do
    # 2026-12-01 is a Tuesday; the first Monday is the 7th.
    it 'finds the first Monday in the following week' do
      freeze_puppet_time('2026-12-07 12:00:00')
      is_expected.to run.with_params('Monday', 1, 'grp').and_return(true)
    end

    it 'does not treat the 1st as a Monday' do
      freeze_puppet_time('2026-12-01 12:00:00')
      is_expected.to run.with_params('Monday', 1, 'grp').and_return(false)
    end
  end

  context 'when the weekday is the same as the weekday of the 1st of the month' do
    it 'treats the 1st as the first occurrence' do
      freeze_puppet_time('2026-12-01 12:00:00')
      is_expected.to run.with_params('Tuesday', 1, 'grp').and_return(true)
    end
  end

  context 'with a week 5 that exists in the month' do
    # December 2026 has five Thursdays: 3, 10, 17, 24 and 31.
    it 'is the patch day on the 5th Thursday' do
      freeze_puppet_time('2026-12-31 12:00:00')
      is_expected.to run.with_params('Thursday', 5, 'grp').and_return(true)
    end

    it 'is not the patch day on the 4th Thursday when week 5 is requested' do
      freeze_puppet_time('2026-12-24 12:00:00')
      is_expected.to run.with_params('Thursday', 5, 'grp').and_return(false)
    end
  end

  context 'with a week that does not exist in the month' do
    # February 2026 has only four Thursdays (5, 12, 19, 26).
    it 'is never a patch day for week 5' do
      %w[2026-02-05 2026-02-12 2026-02-19 2026-02-26].each do |d|
        freeze_puppet_time("#{d} 12:00:00")
        is_expected.to run.with_params('Thursday', 5, 'grp').and_return(false)
      end
    end
  end

  context 'with a node UTC offset' do
    # 2026-12-17 23:00 UTC is already Friday the 18th in UTC+2.
    context 'when the fact is not available' do
      let(:facts) { {} }

      it 'falls back to UTC' do
        freeze_puppet_time('2026-12-17 23:00:00')
        is_expected.to run.with_params('Thursday', 3, 'grp').and_return(true)
      end
    end

    context 'when the offset is 0' do
      it 'stays on the UTC date' do
        freeze_puppet_time('2026-12-17 23:00:00')
        is_expected.to run.with_params('Thursday', 3, 'grp').and_return(true)
      end
    end

    context 'when the offset moves the node into the next day' do
      let(:facts) { { patching_as_code_utc_offset: 2.0 } }

      it 'is no longer the patch day' do
        freeze_puppet_time('2026-12-17 23:00:00')
        is_expected.to run.with_params('Thursday', 3, 'grp').and_return(false)
      end

      it 'is the patch day for the following Friday' do
        freeze_puppet_time('2026-12-17 23:00:00')
        is_expected.to run.with_params('Friday', 3, 'grp').and_return(true)
      end
    end

    context 'when the offset moves the node into the previous day' do
      let(:facts) { { patching_as_code_utc_offset: -5.0 } }

      it 'is still the previous day locally' do
        freeze_puppet_time('2026-12-18 02:00:00')
        is_expected.to run.with_params('Thursday', 3, 'grp').and_return(true)
      end
    end
  end

  context 'with invalid input' do
    before { freeze_puppet_time('2026-12-17 12:00:00') }

    it { is_expected.to run.with_params('Funday', 3, 'grp').and_raise_error(ArgumentError) }
    it { is_expected.to run.with_params('Thursday', 'third', 'grp').and_raise_error(ArgumentError) }
    it { is_expected.to run.with_params('Thursday', %w[1 3], 'grp').and_raise_error(%r{must be configured as an integer or an array of integers}) }
    it { is_expected.to run.with_params('Thursday', 3).and_raise_error(ArgumentError) }
  end
end
