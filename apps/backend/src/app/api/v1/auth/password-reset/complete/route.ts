import {localVerification} from "../../../../../../modules/auth/local-verification";

export function POST(req:Request){return localVerification(req,"resetComplete");}
