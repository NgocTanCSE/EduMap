// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { authService } from './auth.service';
import { fetchWithRetry } from '@/src/lib/fetch-with-retry';
import { unwrapApiResponse } from '@/src/lib/api-utils';
const API_BASE_URL = '/api/career';
class CareerService {
    private async fetchWithAuth(url: string, options: RequestInit = {}) {
        const accessToken = authService.getAccessToken();
        const headers = {
            'Content-Type': 'application/json',
            ...(accessToken ? { 'Authorization': `Bearer ${accessToken}` } : {}),
            ...options.headers,
        } as any;
        const response = await fetchWithRetry(url, { ...options, headers });
        if (!response.ok) {
            const errorData = await response.json().catch(() => ({}));
            throw new Error(errorData.message || 'API request failed');
        }
        return unwrapApiResponse<any>(await response.json());
    }
    async getCareerPaths(field?: string) {
        const url = field ? `${API_BASE_URL}/paths?field=${field}` : `${API_BASE_URL}/paths`;
        return this.fetchWithAuth(url);
    }
    async getCareerPathById(id: string) {
        return this.fetchWithAuth(`${API_BASE_URL}/paths/${id}`);
    }
    async getSkillRoadmap(careerId: string) {
        return this.fetchWithAuth(`${API_BASE_URL}/roadmap/${careerId}`);
    }
    async searchJobs(params: any) {
        const query = new URLSearchParams(params).toString();
        return this.fetchWithAuth(`${API_BASE_URL}/jobs?${query}`);
    }
    async getJobById(id: string) {
        return this.fetchWithAuth(`${API_BASE_URL}/jobs/${id}`);
    }
    async createJob(jobData: any) {
        return this.fetchWithAuth(`${API_BASE_URL}/jobs`, {
            method: 'POST',
            body: JSON.stringify(jobData),
        });
    }
    async getUserSkills() {
        return this.fetchWithAuth(`${API_BASE_URL}/user-skills`);
    }
    async addUserSkill(skillData: any) {
        return this.fetchWithAuth(`${API_BASE_URL}/user-skills`, {
            method: 'POST',
            body: JSON.stringify(skillData),
        });
    }
    async deleteUserSkill(id: string) {
        return this.fetchWithAuth(`${API_BASE_URL}/user-skills/${id}`, {
            method: 'DELETE',
        });
    }
    async getUserCareers() {
        return this.fetchWithAuth(`${API_BASE_URL}/user-careers`);
    }
    async addUserCareer(careerData: any) {
        return this.fetchWithAuth(`${API_BASE_URL}/user-careers`, {
            method: 'POST',
            body: JSON.stringify(careerData),
        });
    }
    async applyToJob(applicationData: any) {
        return this.fetchWithAuth(`${API_BASE_URL}/applications`, {
            method: 'POST',
            body: JSON.stringify(applicationData),
        });
    }
    async getUserApplications() {
        return this.fetchWithAuth(`${API_BASE_URL}/applications`);
    }
    async getAIAdvice() {
        return this.fetchWithAuth(`${API_BASE_URL}/ai-advice`);
    }

    async uploadResume(file: File) {
        const formData = new FormData();
        formData.append('file', file);
        const response = await this.fetchWithAuth(`${API_BASE_URL}/upload-resume`, {
            method: 'POST',
            body: formData,
        });
        const data = unwrapApiResponse<any>(response);
        return { url: data?.url };
    }

    async getCareerSuggestions() {
        const response = await this.fetchWithAuth(`${API_BASE_URL}/suggest`, { method: 'POST' });
        const data = unwrapApiResponse<any>(response);
        const suggestions = Array.isArray(data) ? data : (data?.top_suggestions || []);
        return { top_suggestions: suggestions };
    }
}
export const careerService = new CareerService();
