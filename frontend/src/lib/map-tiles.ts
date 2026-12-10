export const MAP_TILE_STYLE = 'voyager';

export const MAP_TILE_SUBDOMAINS: string = 'abcd';

export function getTileUrl(): string {
    const key = process.env.NEXT_PUBLIC_CARTO_API_KEY;
    if (key) {

        return `https://{s}.basemaps.cartocdn.com/rastertiles/${MAP_TILE_STYLE}/{z}/{x}/{y}{r}.png?key=${key}`;
    }

    return `https://{s}.basemaps.cartocdn.com/rastertiles/${MAP_TILE_STYLE}/{z}/{x}/{y}.png`;
}

export function getTileAttribution(): string {
    return '© <a href="https://carto.com/attribution/">CARTO</a> contributors';
}
