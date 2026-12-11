// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 NgocTanCSE and contributors
//
// Licensed under the Apache License, Version 2.0; see LICENSE.

import { authService } from './auth.service';
import { fetchWithRetry } from '@/src/lib/fetch-with-retry';
import { unwrapApiResponse } from '@/src/lib/api-utils';
export interface SharedItem {
    id: string;
    name: string;
    category: string;
    description: string;
    status: string;
    ownerId?: string;
    createdAt?: string;
    lat?: number | null;
    lng?: number | null;
}
export interface BorrowRequest {
    id: string;
    itemId?: string;
    requesterId?: string;
    message: string;
    status: string;
    createdAt?: string;
    item: SharedItem;
}
export interface IncomingBorrowRequest {
    id: string;
    itemId?: string;
    itemName?: string;
    category?: string;
    requesterId?: string;
    requesterName: string;
    message?: string;
    status: string;
    createdAt?: string;
}
class ShareService {
    private readonly API_URL = '/api/share';
    async createItem(name: string, description: string, category: string, lat?: number, lng?: number, address?: string): Promise<any> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập để chia sẻ');
        try {
            const response = await fetchWithRetry(`${this.API_URL}/items`, {
                method: 'POST',
                headers: {
                    'Authorization': `Bearer ${token}`,
                    'Content-Type': 'application/json',
                },
                body: JSON.stringify({ name, description, category, lat: lat ?? null, lng: lng ?? null, address: address ?? null }),
            });
            const data = await response.json();
            if (!response.ok)
                throw new Error(data.message || 'Thêm tài liệu thất bại');
            return data;
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async getItems(category?: string): Promise<SharedItem[]> {
        try {
            const url = category ? `${this.API_URL}/items?category=${category}` : `${this.API_URL}/items`;
            const response = await fetchWithRetry(url);
            if (!response.ok)
                throw new Error('Không thể tải danh sách tài liệu');
            return unwrapApiResponse<any>(await response.json());
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async requestItem(itemId: string, message: string): Promise<any> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập để mượn');
        try {
            const response = await fetchWithRetry(`${this.API_URL}/items/${itemId}/request`, {
                method: 'POST',
                headers: {
                    'Authorization': `Bearer ${token}`,
                    'Content-Type': 'application/json',
                },
                body: JSON.stringify({ message }),
            });
            const data = await response.json();
            if (!response.ok)
                throw new Error(data.message || 'Mượn thất bại');
            return data;
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async getMyRequests(): Promise<BorrowRequest[]> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập');
        try {
            const response = await fetchWithRetry(`${this.API_URL}/requests`, {
                headers: { 'Authorization': `Bearer ${token}` }
            });
            if (!response.ok)
                throw new Error('Không thể tải danh sách yêu cầu');
            return unwrapApiResponse<any>(await response.json());
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async getIncomingRequests(): Promise<IncomingBorrowRequest[]> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập');
        try {
            const response = await fetchWithRetry(`${this.API_URL}/incoming-requests`, {
                headers: { 'Authorization': `Bearer ${token}` }
            });
            if (!response.ok)
                throw new Error('Không thể tải yêu cầu mượn tới bạn');
            const payload = unwrapApiResponse<any>(await response.json());
            return Array.isArray(payload) ? payload : (payload?.items ?? []);
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async updateRequestStatus(id: string, status: 'approved' | 'rejected'): Promise<any> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập');
        try {
            const response = await fetchWithRetry(`${this.API_URL}/requests/${id}/status`, {
                method: 'PATCH',
                headers: {
                    'Authorization': `Bearer ${token}`,
                    'Content-Type': 'application/json',
                },
                body: JSON.stringify({ status }),
            });
            const data = await response.json();
            if (!response.ok)
                throw new Error(data.message || 'Không cập nhật được yêu cầu mượn');
            return unwrapApiResponse(data);
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async returnItem(itemId: string): Promise<any> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập');
        try {
            const response = await fetchWithRetry(`${this.API_URL}/items/${itemId}/return`, {
                method: 'POST',
                headers: { 'Authorization': `Bearer ${token}` },
            });
            const data = await response.json();
            if (!response.ok)
                throw new Error(data.message || 'Không xác nhận được việc nhận lại đồ');
            return unwrapApiResponse(data);
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
}
export const shareService = new ShareService();
