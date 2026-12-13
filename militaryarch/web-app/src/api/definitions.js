import { errorMessage, http } from './http';
import { asObject, normalizeNumericId, unwrapData } from './normalize';

function asList(value) {
  return Array.isArray(value) ? value : [];
}

function firstMap(value) {
  if (Array.isArray(value)) return asObject(value[0]);
  return asObject(value);
}

function flagInt(value) {
  if (value === true || value === 'true') return 1;
  if (typeof value === 'number') return value ? 1 : 0;
  const parsed = Number.parseInt(String(value ?? ''), 10);
  return Number.isNaN(parsed) ? 0 : parsed;
}

export function normalizeDefinitions(raw, commanderNid = '') {
  const data = unwrapData(raw);
  const userInfo = firstMap(data.USERINFO ?? data.userInfo);
  const nid = normalizeNumericId(commanderNid || userInfo.NID);

  const officers = asList(data.OFFICERS)
    .map((row) => {
      const item = asObject(row);
      return {
        nid: normalizeNumericId(item.NID ?? item.nid),
        name: String(item.OFF_NAME ?? item.officer_name ?? '').trim(),
        rankName: String(item.RANK_NAME ?? item.rank_name ?? '').trim(),
        rankId: normalizeNumericId(item.RANK_NO ?? item.rank_id),
        branchCode: normalizeNumericId(item.BRANCH_NO ?? item.branch_code),
        branchName: String(item.BRANCH_NAME ?? item.branch_name ?? '').trim(),
        isComm: flagInt(item.IS_COMM ?? item.is_comm),
      };
    })
    .filter((officer) => officer.nid && officer.nid !== nid);

  const branches = asList(data.BRANCHES).map((row) => {
    const item = asObject(row);
    return {
      code: normalizeNumericId(item.BRANCH_NO ?? item.branch_code),
      name: String(item.BRANCH_NAME ?? item.branch_name ?? '').trim(),
      headNid: normalizeNumericId(item.CIV_ID_CARD_NO ?? item.branch_head_nid),
      isMain: flagInt(item.IS_MAIN_BRANCH ?? item.is_main_branch),
    };
  });

  const tasherat = asList(data.TASHERAT).map((row, index) => {
    const item = asObject(row);
    return {
      code: String(item.DCSN_STMT_CODE ?? item.tasherat_code ?? index).trim(),
      name: String(item.DCSN_STMT_NAME ?? item.tasherat_name ?? '').trim(),
    };
  }).filter((item) => item.name);

  return {
    branchCode: normalizeNumericId(userInfo.BRANCH_NO ?? userInfo.branch_code),
    officers,
    branches,
    tasherat,
  };
}

/// POST Getjsonfile — body { unitCode, nationalId } مثل تطبيق التابلت.
export async function fetchDefinitions(user) {
  const unitCode =
    normalizeNumericId(user?.calc_tnz_unit_code) ||
    normalizeNumericId(user?.hia_unit_code);
  const nationalId = normalizeNumericId(user?.nid);

  if (!unitCode || !nationalId) {
    return { ok: false, message: 'بيانات الوحدة أو الرقم القومي غير متوفرة' };
  }

  try {
    const response = await http.post('Getjsonfile', {
      unitCode,
      nationalId,
    });
    return {
      ok: true,
      definitions: normalizeDefinitions(response.data, nationalId),
    };
  } catch (error) {
    return { ok: false, message: errorMessage(error) };
  }
}
