# frozen_string_literal: true

require 'spec_helper'

describe 'patching_as_code::dedupe_arch' do
  context 'with valid input' do
    it 'collapses a package present in several architectures to its bare name' do
      is_expected.to run.with_params(['glibc.x86_64', 'glibc.i686']).and_return(['glibc'])
    end

    it 'keeps the architecture suffix when only one architecture is present' do
      is_expected.to run.with_params(['bash.x86_64', 'openssl.x86_64']).and_return(['bash.x86_64', 'openssl.x86_64'])
    end

    it 'keeps noarch packages that have no other architecture' do
      is_expected.to run.with_params(['tzdata.noarch']).and_return(['tzdata.noarch'])
    end

    it 'keeps the architecture suffix of a lone i386 package' do
      is_expected.to run.with_params(['glibc.i386']).and_return(['glibc.i386'])
    end

    it 'collapses i386 together with x86_64' do
      is_expected.to run.with_params(['glibc.i386', 'glibc.x86_64']).and_return(['glibc'])
    end

    it 'collapses a package present in three architectures to its bare name once' do
      is_expected.to run.with_params(['glibc.x86_64', 'glibc.i686', 'glibc.noarch']).and_return(['glibc'])
    end

    it 'collapses noarch together with another architecture' do
      is_expected.to run.with_params(['foo.noarch', 'foo.x86_64']).and_return(['foo'])
    end

    it 'treats exact duplicates as multi-arch and returns the bare name once' do
      is_expected.to run.with_params(['bash.x86_64', 'bash.x86_64']).and_return(['bash'])
    end

    it 'leaves packages without an architecture suffix alone' do
      is_expected.to run.with_params(%w[git vim]).and_return(%w[git vim])
    end

    it 'handles a mix of collapsed and untouched packages' do
      is_expected.to run.with_params(['glibc.x86_64', 'bash.x86_64', 'glibc.i686'])
                        .and_return(['glibc', 'bash.x86_64'])
    end
  end

  context 'with invalid input' do
    it 'returns an empty array for an empty array' do
      is_expected.to run.with_params([]).and_return([])
    end

    it 'rejects a non-array argument' do
      is_expected.to run.with_params('glibc.x86_64').and_raise_error(ArgumentError)
    end

    it 'rejects a call without arguments' do
      is_expected.to run.with_params.and_raise_error(ArgumentError)
    end
  end
end
