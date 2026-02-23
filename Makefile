# Copyright 2026 SwitchPost Authors
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

.PHONY: lint lint-switchpost lint-dashboard lint-operator test test-switchpost test-dashboard test-operator template template-switchpost template-dashboard template-operator

lint: lint-switchpost lint-dashboard lint-operator

lint-switchpost:
	helm lint charts/switchpost/

lint-dashboard:
	helm lint charts/switchpost-dashboard/

lint-operator:
	helm lint charts/switchpost-operator/

test: test-switchpost test-dashboard test-operator

test-switchpost:
	helm unittest charts/switchpost/

test-dashboard:
	helm unittest charts/switchpost-dashboard/

test-operator:
	helm unittest charts/switchpost-operator/

template: template-switchpost template-dashboard template-operator

template-switchpost:
	helm template test charts/switchpost/

template-dashboard:
	helm template test charts/switchpost-dashboard/

template-operator:
	helm template test charts/switchpost-operator/
