import { authService } from "./auth.service";
import { fetchWithRetry } from "@/src/lib/fetch-with-retry";
import { unwrapApiResponse } from "@/src/lib/api-utils";
const API_BASE_URL = "/api/resource-exchange";
export type ResourceType = "book" | "device" | "volunteer_hours";
export type ResourceStatus = "available" | "reserved" | "unavailable";
export type RequestUrgency = "critical" | "high" | "medium" | "low";
export type RequestStatus = "open" | "filled" | "closed";
export type MatchStatus = "pending" | "accepted" | "rejected" | "completed";
export interface Resource {
    id: string;
    type: ResourceType;
    title: string;
    description?: string;
    condition: number;
    location: string;
    lat?: number;
    lng?: number;
    available_from?: string | null;
    cost: number;
    contact_method?: string;
    status: ResourceStatus;
    is_verified: boolean;
    tags: string[];
    metadata?: Record<string, any>;
    created_at: string;
    updated_at: string;
}
export interface ResourceRequest {
    id: string;
    need_type: ResourceType;
    title: string;
    description?: string;
    urgency: RequestUrgency;
    location: string;
    lat?: number;
    lng?: number;
    deadline?: string | null;
    preferred_min_condition: number;
    contact_method?: string;
    status: RequestStatus;
    tags: string[];
    created_at: string;
    updated_at: string;
}
export interface ResourceMatch {
    id: string;
    resource_id: string;
    request_id: string;
    match_score: number;
    explanation?: string;
    status: MatchStatus;
    scheduled_pickup?: string | null;
    transport_plan?: string | null;
    created_at: string;
    updated_at: string;
    resource?: Resource;
    request?: ResourceRequest;
}
export interface MatchResult {
    resource_id: string;
    request_id: string;
    match_score: number;
    explanation: string;
    match_reasons: string[];
    next_steps: string[];
    scheduled_pickup?: string | null;
    resource?: any;
    request?: any;
}
export interface TransportSlot {
    resource_id: string;
    request_id: string;
    pickup_datetime: string;
    pickup_order: number;
}
export interface MatchResourcesResponse {
    ranked_matches: MatchResult[];
    transport_plan?: TransportSlot[];
    pre_filter_summary: {
        total_resources: number;
        total_requests: number;
        pre_filtered_pairs: number;
        max_pairs: number;
    };
    degraded: boolean;
    reason?: string;
}
export interface CreateResourcePayload {
    type: ResourceType;
    title: string;
    description?: string;
    condition: number;
    location: string;
    lat?: number;
    lng?: number;
    available_from?: string;
    cost?: number;
    contact_method?: string;
    tags?: string[];
    metadata?: Record<string, any>;
}
export interface CreateResourceRequestPayload {
    need_type: ResourceType;
    title: string;
    description?: string;
    urgency: RequestUrgency;
    location: string;
    lat?: number;
    lng?: number;
    deadline?: string;
    preferred_min_condition?: number;
    contact_method?: string;
    tags?: string[];
}
class ResourceExchangeService {
    private async fetchWithAuth(url: string, options: RequestInit = {}) {
        const accessToken = authService.getAccessToken();
        const headers = {
            "Content-Type": "application/json",
            ...(accessToken ? { Authorization: `Bearer ${accessToken}` } : {}),
            ...options.headers,
        } as any;
        const response = await fetchWithRetry(url, { ...options, headers });
        if (!response.ok) {
            const errorData = await response.json().catch(() => ({}));
            throw new Error(errorData.message || "API request failed");
        }
        return unwrapApiResponse<any>(await response.json());
    }
    async getResources(params?: {
        page?: number;
        limit?: number;
        type?: string;
        status?: string;
        location?: string;
    }): Promise<{
        items: Resource[];
        meta: any;
    }> {
        const qs = new URLSearchParams();
        if (params?.page)
            qs.append("page", String(params.page));
        if (params?.limit)
            qs.append("limit", String(params.limit));
        if (params?.type)
            qs.append("type", params.type);
        if (params?.status)
            qs.append("status", params.status);
        if (params?.location)
            qs.append("location", params.location);
        const query = qs.toString();
        const url = query
            ? `${API_BASE_URL}/resources?${query}`
            : `${API_BASE_URL}/resources`;
        return this.fetchWithAuth(url);
    }
    async getResourceById(id: string): Promise<Resource> {
        return this.fetchWithAuth(`${API_BASE_URL}/resources/${id}`);
    }
    async createResource(data: CreateResourcePayload): Promise<Resource> {
        return this.fetchWithAuth(`${API_BASE_URL}/resources`, {
            method: "POST",
            body: JSON.stringify(data),
        });
    }
    async getRequests(params?: {
        page?: number;
        limit?: number;
        need_type?: string;
        status?: string;
        location?: string;
    }): Promise<{
        items: ResourceRequest[];
        meta: any;
    }> {
        const qs = new URLSearchParams();
        if (params?.page)
            qs.append("page", String(params.page));
        if (params?.limit)
            qs.append("limit", String(params.limit));
        if (params?.need_type)
            qs.append("need_type", params.need_type);
        if (params?.status)
            qs.append("status", params.status);
        if (params?.location)
            qs.append("location", params.location);
        const query = qs.toString();
        const url = query
            ? `${API_BASE_URL}/requests?${query}`
            : `${API_BASE_URL}/requests`;
        return this.fetchWithAuth(url);
    }
    async getRequestById(id: string): Promise<ResourceRequest> {
        return this.fetchWithAuth(`${API_BASE_URL}/requests/${id}`);
    }
    async createRequest(data: CreateResourceRequestPayload): Promise<ResourceRequest> {
        return this.fetchWithAuth(`${API_BASE_URL}/requests`, {
            method: "POST",
            body: JSON.stringify(data),
        });
    }
    async matchResources(params?: {
        region?: string;
        type?: string;
        max_results?: number;
    }): Promise<MatchResourcesResponse> {
        return this.fetchWithAuth(`${API_BASE_URL}/match`, {
            method: "POST",
            body: JSON.stringify(params || {}),
        });
    }
    async getCachedMatches(refresh?: boolean): Promise<any> {
        const qs = refresh ? '?refresh=true' : '';
        return this.fetchWithAuth(`${API_BASE_URL}/cached-matches${qs}`);
    }
    /** `GET /api/resource-exchange/matches` — các cặp ghép đã lưu (vòng đời thật). */
    async getMatches(params?: {
        resource_id?: string;
        request_id?: string;
        status?: MatchStatus;
    }): Promise<{
        items: ResourceMatch[];
        total: number;
    }> {
        const qs = new URLSearchParams();
        if (params?.resource_id)
            qs.append("resource_id", params.resource_id);
        if (params?.request_id)
            qs.append("request_id", params.request_id);
        if (params?.status)
            qs.append("status", params.status);
        const query = qs.toString();
        const url = query ? `${API_BASE_URL}/matches?${query}` : `${API_BASE_URL}/matches`;
        const raw = await this.fetchWithAuth(url);
        // Backend Rust trả camelCase (resourceId/requestId/matchScore/createdAt) —
        // chuẩn hoá về shape `ResourceMatch` (snake_case) để trang dùng thống nhất.
        const items = (raw?.items || []).map((row: any): ResourceMatch => ({
            id: String(row.id ?? ""),
            resource_id: String(row.resource_id ?? row.resourceId ?? ""),
            request_id: String(row.request_id ?? row.requestId ?? ""),
            match_score: Number(row.match_score ?? row.matchScore ?? 0),
            explanation: row.explanation ?? undefined,
            status: (row.status ?? "pending") as MatchStatus,
            scheduled_pickup: row.scheduled_pickup ?? row.scheduledPickup ?? null,
            transport_plan: row.transport_plan ?? row.transportPlan ?? null,
            created_at: String(row.created_at ?? row.createdAt ?? ""),
            updated_at: String(row.updated_at ?? row.updatedAt ?? ""),
        }));
        return { items, total: Number(raw?.total ?? items.length) };
    }
    /** `POST /api/resource-exchange/matches` — lưu cặp ghép AI đề xuất (pending). */
    async saveMatch(payload: SaveMatchPayload): Promise<{ id: string; status: MatchStatus; existing?: boolean }> {
        return this.fetchWithAuth(`${API_BASE_URL}/matches`, {
            method: "POST",
            body: JSON.stringify(payload),
        });
    }
    /** `PATCH /api/resource-exchange/matches/{id}/status` — đổi trạng thái cặp ghép. */
    async updateMatchStatus(id: string, status: MatchStatus): Promise<any> {
        return this.fetchWithAuth(`${API_BASE_URL}/matches/${id}/status`, {
            method: "PATCH",
            body: JSON.stringify({ status }),
        });
    }
}

export interface SaveMatchPayload {
    resource_id: string;
    request_id: string;
    match_score?: number;
    explanation?: string | null;
    scheduled_pickup?: string | null;
}
export const resourceExchangeService = new ResourceExchangeService();
