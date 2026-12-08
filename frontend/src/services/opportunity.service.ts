import { authService } from './auth.service';
import { fetchWithRetry } from '@/src/lib/fetch-with-retry';
import { unwrapApiResponse } from '@/src/lib/api-utils';
export interface Opportunity {
    id: string;
    title: string;
    category: string;
    description: string;
    url?: string | null;
    location: {
        lat?: number;
        lng?: number;
    } | null;
    address: string | null;
    deadline: string | null;
    is_team_finding_open: boolean;
    tags: string[];
    created_at: string;
    organization?: string | null;
    requirements?: string | null;
    benefits?: string | null;
    status?: string | null;
}

/**
 * Backend trả `type` / `isTeamFindingOpen` / `createdAt` / `fieldTags`, nhưng
 * interface và mọi trang đọc `category` / `is_team_finding_open` / `created_at`
 * / `tags`. Không chuẩn hoá thì danh sách Cơ hội hiện category rỗng, badge tìm
 * đồng đội không bao giờ hiện, và bộ lọc gửi nhãn tiếng Việt ("Cuộc thi") so với
 * giá trị DB (`competition`) nên luôn trả 0 dòng — chỉ một nguồn duy nhất ở đây.
 */
function normalizeOpportunity(raw: any): Opportunity {
    const tags = raw?.tags ?? raw?.fieldTags ?? raw?.field_tags;
    return {
        ...raw,
        id: String(raw?.id ?? ""),
        title: raw?.title ?? "",
        category: raw?.category ?? raw?.type ?? "other",
        description: raw?.description ?? "",
        url: raw?.url ?? raw?.apply_url ?? raw?.applyUrl ?? null,
        address: raw?.address ?? null,
        deadline: raw?.deadline ?? null,
        is_team_finding_open: Boolean(
            raw?.is_team_finding_open ?? raw?.isTeamFindingOpen ?? false,
        ),
        tags: Array.isArray(tags) ? tags.map(String) : [],
        created_at: raw?.created_at ?? raw?.createdAt ?? "",
        status: raw?.status ?? null,
    };
}
class OpportunityService {
    private readonly API_URL = '/api/opportunities';
    async getOpportunities(type?: string, field?: string, bounds?: string): Promise<Opportunity[]> {
        try {
            const params = new URLSearchParams();
            if (type)
                params.append('type', type);
            if (field)
                params.append('field', field);
            if (bounds)
                params.append('bounds', bounds);
            const response = await fetchWithRetry(`${this.API_URL}?${params.toString()}`);
            if (!response.ok)
                throw new Error('Không thể tải danh sách cơ hội');
            const data = await response.json();
            const payload = unwrapApiResponse<any>(data);
            const items = Array.isArray(payload) ? payload : Array.isArray(payload?.items) ? payload.items : [];
            return items.map(normalizeOpportunity);
        }
        catch (error) {
            console.error(error);
            throw error;
        }
    }
    async getOpportunityById(id: string): Promise<Opportunity> {
        try {
            const response = await fetchWithRetry(`${this.API_URL}/${id}`);
            if (!response.ok)
                throw new Error('Không thể tải chi tiết cơ hội');
            const data = await response.json();
            return normalizeOpportunity(unwrapApiResponse(data));
        }
        catch (error) {
            throw error;
        }
    }
    async toggleTeamFinding(id: string): Promise<Opportunity> {
        const token = authService.getAccessToken();
        if (!token)
            throw new Error('Vui lòng đăng nhập');
        try {
            const response = await fetchWithRetry(`${this.API_URL}/${id}/team-finding`, {
                method: 'POST',
                headers: {
                    'Authorization': `Bearer ${token}`
                }
            });
            if (!response.ok)
                throw new Error('Cập nhật trạng thái thất bại');
            const data = await response.json();
            return normalizeOpportunity(unwrapApiResponse(data));
        }
        catch (error) {
            throw error;
        }
    }
}
export const opportunityService = new OpportunityService();
